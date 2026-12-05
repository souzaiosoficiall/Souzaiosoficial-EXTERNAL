#import "WQRemotePatchBindings.h"
#import "WQAccess.h"
#import "WQApps.h"
#import "WQLaunchServices.h"
#import <sys/stat.h>

static BOOL wq_remote_safe_component(NSString *value)
{
    return value.length && ![value containsString:@".."] &&
        ![value containsString:@"\\"] && ![value containsString:@":"] &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSString *wq_remote_relative_directory(NSString *configured, NSString *filename)
{
    NSString *value = [configured stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *privateRoot = @"/private/var/mobile/Containers/Data/Application/";
    NSString *publicRoot = @"/var/mobile/Containers/Data/Application/";
    if ([value hasPrefix:publicRoot]) value = [@"/private" stringByAppendingString:value];
    if ([value hasPrefix:privateRoot]) {
        NSString *afterRoot = [value substringFromIndex:privateRoot.length];
        NSRange slash = [afterRoot rangeOfString:@"/"];
        if (slash.location == NSNotFound) return nil;
        value = [afterRoot substringFromIndex:slash.location + 1];
    }
    while ([value hasPrefix:@"/"]) value = [value substringFromIndex:1];
    while ([value hasSuffix:@"/"]) value = [value substringToIndex:value.length - 1];
    if ([value.lastPathComponent isEqualToString:filename]) value = value.stringByDeletingLastPathComponent;
    if (!value.length) return nil;
    NSArray<NSString *> *parts = [value pathComponents];
    if (!parts.count || ![@[@"Documents", @"Library", @"tmp"] containsObject:parts.firstObject]) return nil;
    for (NSString *part in parts) if (!wq_remote_safe_component(part)) return nil;
    return [parts componentsJoinedByString:@"/"];
}

static NSString *wq_remote_container(NSString *bundleID, NSString **errorText)
{
    if (!bundleID.length || [bundleID containsString:@"/"] || [bundleID containsString:@"\\"] ||
        [bundleID isEqualToString:NSBundle.mainBundle.bundleIdentifier]) {
        if (errorText) *errorText = @"Bundle ID de destino inválido.";
        return nil;
    }
    NSString *resolverError = nil;
    NSString *container = wq_app_data_container_for_bundle_id(bundleID, &resolverError);
    if (!container.length) {
        // Retry through the same LaunchServices provider used by the Apps screen.
        for (NSString *candidate in wq_ls_container_paths(nil)) {
            if (![candidate hasPrefix:@"/private/var/mobile/Containers/Data/Application/"]) continue;
            if (![wq_bundle_id_for_container(candidate) isEqualToString:bundleID]) continue;
            struct stat st = {0};
            if (wq_grant(candidate) && wq_stat(candidate, &st) && S_ISDIR(st.st_mode)) {
                container = candidate;
                break;
            }
        }
    }
    if (!container.length) {
        wq_log(@"external-v2: remote binding não encontrou %@ (%@)", bundleID, resolverError ?: @"sem detalhe");
        if (errorText) *errorText = [NSString stringWithFormat:@"O aplicativo %@ não foi encontrado neste dispositivo.", bundleID];
        return nil;
    }
    struct stat st = {0};
    NSString *label = wq_bundle_id_for_container(container);
    if (![label isEqualToString:bundleID] || !wq_grant(container) || !wq_stat(container, &st) || !S_ISDIR(st.st_mode)) {
        if (errorText) *errorText = @"O container localizado não corresponde ao aplicativo autorizado.";
        return nil;
    }
    wq_log(@"external-v2: remote binding resolveu %@ -> %@", bundleID, container.lastPathComponent);
    return container;
}

static NSString *wq_remote_existing_directory(NSString *container, NSString *relativeDirectory,
                                               NSString **errorText)
{
    NSString *current = container;
    for (NSString *component in [relativeDirectory pathComponents]) {
        NSString *listError = nil;
        wq_grant(current);
        NSArray<NSString *> *children = wq_list(current, &listError);
        if (!children || ![children containsObject:component]) {
            NSString *candidate = [current stringByAppendingPathComponent:component];
            struct stat st = {0};
            if (!wq_grant(current) || !wq_stat(candidate, &st) || !S_ISDIR(st.st_mode)) {
                wq_log(@"external-v2: componente ausente %@ (%@)", candidate, listError ?: @"não listado");
                if (errorText) *errorText = [NSString stringWithFormat:@"O diretório de destino não existe: %@", relativeDirectory];
                return nil;
            }
        }
        current = [current stringByAppendingPathComponent:component];
    }
    struct stat st = {0};
    if (!wq_grant(current) || !wq_stat(current, &st) || !S_ISDIR(st.st_mode)) {
        if (errorText) *errorText = [NSString stringWithFormat:@"O diretório de destino não existe: %@", relativeDirectory];
        return nil;
    }
    return current;
}

BOOL wq_remote_binding_install(NSString *sourcePath, NSString *bundleID, NSString *directory,
                               NSString *filename, NSString **errorText)
{
    if (errorText) *errorText = nil;
    if (!sourcePath.length || !wq_remote_safe_component(bundleID) || !wq_remote_safe_component(filename) ||
        [filename containsString:@"/"] || ![filename.lastPathComponent isEqualToString:filename]) {
        if (errorText) *errorText = @"Os dados da função são inválidos.";
        return NO;
    }
    struct stat sourceStat = {0};
    if (!wq_stat(sourcePath, &sourceStat) || !S_ISREG(sourceStat.st_mode) || sourceStat.st_size == 0) {
        if (errorText) *errorText = @"O arquivo autorizado está vazio ou indisponível.";
        return NO;
    }
    NSString *relativeDirectory = wq_remote_relative_directory(directory, filename);
    if (!relativeDirectory.length) {
        if (errorText) *errorText = @"O diretório deve começar por Documents/, Library/ ou tmp/.";
        return NO;
    }
    NSString *container = wq_remote_container(bundleID, errorText);
    if (!container.length) return NO;
    NSString *targetDirectory = wq_remote_existing_directory(container, relativeDirectory, errorText);
    if (!targetDirectory.length) return NO;
    NSString *target = [targetDirectory stringByAppendingPathComponent:filename];
    struct stat targetStat = {0};
    NSString *copyError = nil;
    BOOL ok = wq_stat(target, &targetStat) && S_ISREG(targetStat.st_mode)
        ? wq_write_from_file_with_backup(target, sourcePath, NULL, &copyError)
        : wq_create_file_from(target, sourcePath, &copyError);
    if (!ok) {
        wq_log(@"external-v2: remote binding recusou %@ (%@)", target, copyError ?: @"sem detalhe");
        if (errorText) *errorText = copyError.length ? copyError : @"A instalação verificada não foi concluída.";
    }
    return ok;
}
