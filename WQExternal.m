#import "WQExternal.h"
#import "WQAccess.h"
#import "WQHealth.h"
#import "WQLocalization.h"
#import <CommonCrypto/CommonDigest.h>
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <math.h>

static NSString *const kWQExternalAPIBaseURL = @"https://extallan-crw4rr9b.manus.space/api/mobile/v1";
static const NSUInteger kWQExternalMaximumPayloadBytes = 18u * 1024u * 1024u;
static const NSInteger kWQExternalPatchButtonTag = NSIntegerMax;
static NSString *const kWQExternalFolderBookmarkKey = @"EXTERNAL.SelectedFolderBookmark.v1";
static NSString *const kWQExternalFolderNameKey = @"EXTERNAL.SelectedFolderName.v1";

static UIColor *WQExternalColor(NSInteger red, NSInteger green, NSInteger blue)
{
    return [UIColor colorWithRed:(CGFloat)red / 255.0 green:(CGFloat)green / 255.0 blue:(CGFloat)blue / 255.0 alpha:1.0];
}

static NSString *WQExternalString(id value)
{
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static NSString *WQExternalServerError(NSData *data, NSString *fallback)
{
    if (!data.length) return fallback;
    id json = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingFragmentsAllowed error:nil];
    if ([json isKindOfClass:NSDictionary.class]) {
        NSString *message = [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : nil;
        if (message.length) return message;
    }
    return fallback;
}

static NSString *WQExternalSHA256(NSData *data)
{
    if (!data) return @"";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

static BOOL WQExternalValidDestination(NSString *directory, NSString *fileName)
{
    if (!directory.length || [directory hasPrefix:@"/"] || !fileName.length) return NO;
    if ([directory containsString:@"\\"] || [fileName containsString:@"/"] || [fileName containsString:@"\\"]) return NO;
    if ([directory rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        [fileName rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return NO;
    if (![directory isEqualToString:@"."]) {
        for (NSString *segment in [directory componentsSeparatedByString:@"/"]) {
            if (!segment.length || [segment isEqualToString:@"."] || [segment isEqualToString:@".."] ) return NO;
        }
    }
    return ![fileName isEqualToString:@"."] && ![fileName isEqualToString:@".."];
}

@interface WQExternalViewController () <UITextFieldDelegate, UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *apiKey;
@property (nonatomic, copy) NSArray<NSDictionary *> *functions;
@property (nonatomic, copy, nullable) NSDictionary *patchFunction;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *operationStates;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *operationVersions;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic, strong) CAEmitterLayer *loginParticlesDownLayer;
@property (nonatomic, strong) CAEmitterLayer *loginParticlesUpLayer;
@property (nonatomic, strong) UITextField *keyField;
@property (nonatomic, strong) UILabel *loginMessageLabel;
@property (nonatomic, strong) UIStackView *dashboardStack;
@property (nonatomic, strong) UILabel *connectionLabel;
@property (nonatomic, strong) UILabel *updateLabel;
@property (nonatomic, copy, nullable) NSString *distributionURL;
@property (nonatomic) BOOL loading;
@property (nonatomic) BOOL working;
@property (nonatomic) BOOL patchConfigurationError;
@property (nonatomic) BOOL folderNeedsValidation;
@property (nonatomic) BOOL folderRevalidationInProgress;
@property (nonatomic, copy, nullable) NSString *folderAccessIssue;
@property (nonatomic, copy, nullable) NSDictionary *pendingFolderFunction;
@end

@implementation WQExternalViewController

- (instancetype)init
{
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.functions = @[];
        self.operationStates = [NSMutableDictionary dictionary];
        self.operationVersions = [NSMutableDictionary dictionary];
        self.folderNeedsValidation = YES;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = WQExternalColor(9, 11, 17);
    self.view.tintColor = WQExternalColor(96, 242, 156);
    self.title = @"EXTERNAL";
    self.navigationController.navigationBarHidden = YES;

    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.HTTPShouldSetCookies = NO;
    configuration.HTTPCookieStorage = nil;
    configuration.URLCache = nil;
    configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    configuration.timeoutIntervalForRequest = 30.0;
    configuration.timeoutIntervalForResource = 90.0;
    self.session = [NSURLSession sessionWithConfiguration:configuration];

    // Login screen removed: start directly on the post-login dashboard.
    // API key remains required for catalog/functions; without it the UI shows empty state.
    self.apiKey = nil;
    self.functions = @[];
    self.patchFunction = nil;
    self.operationStates = [NSMutableDictionary dictionary];
    self.operationVersions = [NSMutableDictionary dictionary];
    [self showDashboardScreen];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applicationBecameActive)
                                               name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    self.loginParticlesDownLayer.frame = bounds;
    self.loginParticlesDownLayer.emitterPosition = CGPointMake(CGRectGetMidX(bounds), CGRectGetMinY(bounds));
    self.loginParticlesDownLayer.emitterSize = CGSizeMake(CGRectGetWidth(bounds), 1.0);
    self.loginParticlesUpLayer.frame = bounds;
    self.loginParticlesUpLayer.emitterPosition = CGPointMake(CGRectGetMidX(bounds), CGRectGetMaxY(bounds));
    self.loginParticlesUpLayer.emitterSize = CGSizeMake(CGRectGetWidth(bounds), 1.0);
}

- (void)dealloc
{
    [self.refreshTimer invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self.session invalidateAndCancel];
}

- (void)presentDestinationFolderPicker
{
    if (self.working || !self.viewIfLoaded.window) return;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)chooseDestinationFolder
{
    self.pendingFolderFunction = nil;
    [self presentDestinationFolderPicker];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
    NSURL *url = urls.firstObject;
    NSError *error = nil;
    BOOL scoped = url && [url startAccessingSecurityScopedResource];
    wq_log(@"external patch folder picker: selected=%@ url=%@ security_scope_started=%@", url.lastPathComponent ?: @"none",
           url.absoluteString ?: @"none", scoped ? @"yes" : @"no");
    NSNumber *isDirectory = nil;
    NSData *bookmark = nil;
    if (!scoped) {
        error = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:1 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"O iOS não concedeu acesso à pasta selecionada. Escolha uma pasta disponível no app Arquivos.")}];
    } else if (![url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&error] || !isDirectory.boolValue) {
        if (!error) error = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:2 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"O item selecionado não é uma pasta.")}];
    } else {
        bookmark = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                    includingResourceValuesForKeys:nil relativeToURL:nil error:&error];
    }
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!bookmark) {
        wq_log(@"external patch folder picker: bookmark_save=FAILED error_domain=%@ error_code=%ld reason=%@",
               error.domain ?: @"none", (long)error.code, error.localizedDescription ?: @"unknown");
        NSDictionary *pending = self.pendingFolderFunction;
        self.pendingFolderFunction = nil;
        if (pending) {
            NSInteger version = [pending[@"version"] respondsToSelector:@selector(integerValue)] ? [pending[@"version"] integerValue] : 1;
            [self finishApplicationForFunction:pending version:version success:NO
                                       message:error.localizedDescription ?: WQLocalized(@"Não foi possível guardar a autorização da pasta.")];
        }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:WQLocalized(@"Pasta não autorizada")
            message:error.localizedDescription ?: WQLocalized(@"Não foi possível autorizar a pasta.") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:WQLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [NSUserDefaults.standardUserDefaults setObject:bookmark forKey:kWQExternalFolderBookmarkKey];
    [NSUserDefaults.standardUserDefaults setObject:url.lastPathComponent ?: WQLocalized(@"Pasta escolhida") forKey:kWQExternalFolderNameKey];
    self.folderAccessIssue = nil;
    self.folderNeedsValidation = NO;
    wq_log(@"external patch folder picker: bookmark_saved=yes folder_name=%@ url=%@", url.lastPathComponent ?: @"unknown", url.absoluteString ?: @"unknown");
    NSDictionary *pending = self.pendingFolderFunction;
    self.pendingFolderFunction = nil;
    [self rebuildDashboardCards];
    if (pending) [self applyFunction:pending];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller
{
    NSDictionary *pending = self.pendingFolderFunction;
    self.pendingFolderFunction = nil;
    if (!pending) return;
    NSInteger version = [pending[@"version"] respondsToSelector:@selector(integerValue)] ? [pending[@"version"] integerValue] : 1;
    [self finishApplicationForFunction:pending version:version success:NO message:WQLocalized(@"Seleção da pasta cancelada.")];
}

- (NSData *)renewBookmarkForFolderURL:(NSURL *)url error:(NSError **)outError
{
    if (![url startAccessingSecurityScopedResource]) {
        if (outError) *outError = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:5 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"O iOS não concedeu acesso à pasta salva. Escolha novamente uma pasta no app Arquivos.")}];
        return nil;
    }
    NSError *error = nil;
    NSData *bookmark = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                  includingResourceValuesForKeys:nil relativeToURL:nil error:&error];
    [url stopAccessingSecurityScopedResource];
    if (!bookmark) {
        if (outError) *outError = error;
        return nil;
    }
    [NSUserDefaults.standardUserDefaults setObject:bookmark forKey:kWQExternalFolderBookmarkKey];
    [NSUserDefaults.standardUserDefaults setObject:url.lastPathComponent ?: WQLocalized(@"Pasta escolhida") forKey:kWQExternalFolderNameKey];
    wq_log(@"external patch bookmark: result=RENEWED folder=%@", url.absoluteString ?: @"none");
    return bookmark;
}

- (NSURL *)resolvedDestinationFolderWithError:(NSError **)outError
{
    NSData *bookmark = [NSUserDefaults.standardUserDefaults dataForKey:kWQExternalFolderBookmarkKey];
    if (!bookmark.length) {
        wq_log(@"external patch folder resolve: no_saved_bookmark");
        if (outError) *outError = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:3 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"Escolha uma pasta no app Arquivos antes de aplicar funções.")}];
        return nil;
    }
    BOOL stale = NO;
    NSError *resolveError = nil;
    NSURL *url = [NSURL URLByResolvingBookmarkData:bookmark options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:&resolveError];
    wq_log(@"external patch folder resolve: result=%@ stale=%@ url=%@ error_domain=%@ error_code=%ld reason=%@",
           url ? @"resolved" : @"FAILED", stale ? @"yes" : @"no", url.absoluteString ?: @"none",
           resolveError.domain ?: @"none", (long)resolveError.code, resolveError.localizedDescription ?: @"none");
    if (url && stale) {
        NSError *renewError = nil;
        if ([self renewBookmarkForFolderURL:url error:&renewError]) {
            stale = NO;
            resolveError = nil;
        } else {
            resolveError = renewError;
        }
    }
    if (outError) *outError = resolveError;
    if (!url || stale) {
        if (!url) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderBookmarkKey];
        [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderNameKey];
        }
        if (outError && !*outError) *outError = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:4 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"A autorização da pasta expirou. Escolha novamente uma pasta no app Arquivos.")}];
        return nil;
    }
    return url;
}

- (void)revalidateSavedDestinationFolder
{
    if (!self.folderNeedsValidation || self.folderRevalidationInProgress) return;
    NSData *bookmark = [NSUserDefaults.standardUserDefaults dataForKey:kWQExternalFolderBookmarkKey];
    self.folderNeedsValidation = NO;
    if (!bookmark.length) { self.folderAccessIssue = nil; return; }
    self.folderRevalidationInProgress = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BOOL stale = NO;
        NSError *failure = nil;
        NSURL *url = [NSURL URLByResolvingBookmarkData:bookmark options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:&failure];
        NSData *renewed = nil;
        BOOL scoped = url && [url startAccessingSecurityScopedResource];
        __block BOOL isDirectory = NO;
        __block BOOL accessorEntered = NO;
        __block NSError *resourceError = nil;
        NSError *coordinationError = nil;
        if (scoped) {
            NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
            [coordinator coordinateReadingItemAtURL:url options:NSFileCoordinatorReadingWithoutChanges error:&coordinationError byAccessor:^(NSURL *readURL) {
                accessorEntered = YES;
                NSNumber *directory = nil;
                if ([readURL getResourceValue:&directory forKey:NSURLIsDirectoryKey error:&resourceError]) isDirectory = directory.boolValue;
            }];
            if (accessorEntered && isDirectory && !coordinationError && stale) {
                NSError *renewError = nil;
                renewed = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark includingResourceValuesForKeys:nil relativeToURL:nil error:&renewError];
                if (!renewed) failure = renewError;
            }
            [url stopAccessingSecurityScopedResource];
        } else if (url) {
            failure = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:6 userInfo:@{NSLocalizedDescriptionKey:
                WQLocalized(@"O iOS não está concedendo acesso à pasta salva. Escolha novamente uma pasta no app Arquivos.")}];
        }
        if (!url && !failure) failure = [NSError errorWithDomain:@"EXTERNALFolderAccess" code:7 userInfo:@{NSLocalizedDescriptionKey:
            WQLocalized(@"A autorização da pasta não pôde ser resolvida. Escolha novamente uma pasta no app Arquivos.")}];
        if (coordinationError) failure = coordinationError;
        if (resourceError) failure = resourceError;
        BOOL valid = scoped && accessorEntered && isDirectory && !coordinationError && !resourceError && (!stale || renewed);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.folderRevalidationInProgress = NO;
            NSData *current = [NSUserDefaults.standardUserDefaults dataForKey:kWQExternalFolderBookmarkKey];
            if (![current isEqualToData:bookmark]) { self.folderNeedsValidation = YES; return; }
            if (valid) {
                if (renewed) {
                    [NSUserDefaults.standardUserDefaults setObject:renewed forKey:kWQExternalFolderBookmarkKey];
                    [NSUserDefaults.standardUserDefaults setObject:url.lastPathComponent ?: WQLocalized(@"Pasta escolhida") forKey:kWQExternalFolderNameKey];
                }
                self.folderAccessIssue = nil;
            } else {
                self.folderAccessIssue = failure.localizedDescription ?: WQLocalized(@"A pasta autorizada não está disponível. Escolha novamente uma pasta no app Arquivos.");
            }
            wq_log(@"external patch bookmark revalidation: result=%@ stale=%@ scoped=%@ is_directory=%@ url=%@ reason_domain=%@ reason_code=%ld reason=%@",
                   valid ? @"VALID" : @"FAILED", stale ? @"yes" : @"no", scoped ? @"yes" : @"no", isDirectory ? @"yes" : @"no",
                   url.absoluteString ?: @"none", failure.domain ?: @"none", (long)failure.code, failure.localizedDescription ?: @"none");
            [self rebuildDashboardCards];
        });
    });
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self revalidateSavedDestinationFolder];
    if (self.apiKey.length) [self startRefreshTimer];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
}

- (void)applicationBecameActive
{
    self.folderNeedsValidation = YES;
    [self revalidateSavedDestinationFolder];
    if (self.apiKey.length) [self refreshCatalog];
}

#pragma mark - Visuals

- (UIView *)backgroundGlow
{
    UIView *glow = [UIView new];
    glow.translatesAutoresizingMaskIntoConstraints = NO;
    glow.userInteractionEnabled = NO;
    glow.backgroundColor = [UIColor clearColor];
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[(id)[WQExternalColor(48, 20, 86) colorWithAlphaComponent:0.58].CGColor,
                        (id)[WQExternalColor(15, 33, 36) colorWithAlphaComponent:0.18].CGColor,
                        (id)UIColor.clearColor.CGColor];
    gradient.startPoint = CGPointMake(0.0, 0.0);
    gradient.endPoint = CGPointMake(1.0, 1.0);
    gradient.frame = CGRectMake(0, 0, 420, 380);
    [glow.layer addSublayer:gradient];
    return glow;
}

- (NSAttributedString *)wordmarkForVIP:(BOOL)vip
{
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"EX" attributes:@{
        NSFontAttributeName: [UIFont fontWithName:@"AvenirNextCondensed-Heavy" size:vip ? 35 : 31] ?: [UIFont systemFontOfSize:31 weight:UIFontWeightBlack],
        NSForegroundColorAttributeName: WQExternalColor(102, 246, 162),
        NSKernAttributeName: @1.0,
        NSStrokeWidthAttributeName: @(-0.35),
        NSStrokeColorAttributeName: WQExternalColor(10, 50, 32),
    }];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"TERNAL" attributes:@{
        NSFontAttributeName: [UIFont fontWithName:@"AvenirNextCondensed-Heavy" size:vip ? 35 : 31] ?: [UIFont systemFontOfSize:31 weight:UIFontWeightBlack],
        NSForegroundColorAttributeName: WQExternalColor(176, 116, 255),
        NSKernAttributeName: @1.0,
        NSStrokeWidthAttributeName: @(-0.35),
        NSStrokeColorAttributeName: WQExternalColor(10, 50, 32),
    }]];
    if (vip) {
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"  VIP" attributes:@{
            NSFontAttributeName: [UIFont fontWithName:@"AvenirNextCondensed-HeavyItalic" size:23] ?: [UIFont systemFontOfSize:21 weight:UIFontWeightBlack],
            NSForegroundColorAttributeName: WQExternalColor(106, 249, 158),
            NSKernAttributeName: @1.0,
            NSBaselineOffsetAttributeName: @1.0,
            NSStrokeWidthAttributeName: @(-0.35),
            NSStrokeColorAttributeName: WQExternalColor(10, 50, 32),
        }]];
    }
    return text;
}

- (UIView *)brandViewWithVIP:(BOOL)vip
{
    UIView *brand = [UIView new];
    brand.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *mark = [UILabel new];
    mark.translatesAutoresizingMaskIntoConstraints = NO;
    mark.attributedText = [self wordmarkForVIP:vip];
    mark.textAlignment = NSTextAlignmentCenter;
    mark.accessibilityLabel = vip ? @"EXTERNAL VIP" : @"EXTERNAL";
    mark.layer.shadowColor = WQExternalColor(74, 240, 147).CGColor;
    mark.layer.shadowOpacity = vip ? 0.48 : 0.26;
    mark.layer.shadowRadius = vip ? 11 : 7;
    mark.layer.shadowOffset = CGSizeZero;
    UILabel *name = [UILabel new];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    name.text = @"Allan IOS";
    name.textColor = WQExternalColor(231, 231, 241);
    name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    name.textAlignment = NSTextAlignmentCenter;
    [brand addSubview:mark];
    [brand addSubview:name];
    [NSLayoutConstraint activateConstraints:@[
        [mark.topAnchor constraintEqualToAnchor:brand.topAnchor],
        [mark.leadingAnchor constraintGreaterThanOrEqualToAnchor:brand.leadingAnchor],
        [mark.trailingAnchor constraintLessThanOrEqualToAnchor:brand.trailingAnchor],
        [mark.centerXAnchor constraintEqualToAnchor:brand.centerXAnchor],
        [name.topAnchor constraintEqualToAnchor:mark.bottomAnchor constant:6],
        [name.centerXAnchor constraintEqualToAnchor:brand.centerXAnchor],
        [name.bottomAnchor constraintEqualToAnchor:brand.bottomAnchor],
    ]];
    return brand;
}

- (UIButton *)primaryButtonWithTitle:(NSString *)title
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = WQExternalColor(29, 111, 76);
    button.layer.cornerRadius = 14;
    button.layer.borderWidth = 1;
    button.layer.borderColor = WQExternalColor(93, 224, 146).CGColor;
    button.layer.shadowColor = WQExternalColor(86, 219, 145).CGColor;
    button.layer.shadowOpacity = 0.18;
    button.layer.shadowRadius = 16;
    button.layer.shadowOffset = CGSizeMake(0, 6);
    button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.tintColor = UIColor.whiteColor;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    return button;
}

- (void)clearContent
{
    [self.loginParticlesDownLayer removeFromSuperlayer];
    [self.loginParticlesUpLayer removeFromSuperlayer];
    self.loginParticlesDownLayer = nil;
    self.loginParticlesUpLayer = nil;
    for (UIView *view in self.view.subviews) [view removeFromSuperview];
}

- (CAEmitterLayer *)newLoginParticleLayerGoingUp:(BOOL)upward
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(8, 8), NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, WQExternalColor(102, 246, 162).CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(1, 1, 6, 6));
    UIImage *particleImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    CAEmitterCell *cell = [CAEmitterCell emitterCell];
    cell.contents = (__bridge id)particleImage.CGImage;
    cell.birthRate = 1.8;
    cell.lifetime = 6.0;
    cell.lifetimeRange = 1.5;
    cell.velocity = 25.0;
    cell.velocityRange = 15.0;
    cell.emissionLongitude = upward ? (CGFloat)-M_PI_2 : (CGFloat)M_PI_2;
    cell.emissionRange = 0.42;
    cell.yAcceleration = upward ? -3.0 : 3.0;
    cell.xAcceleration = upward ? -1.5 : 1.5;
    cell.scale = 0.48;
    cell.scaleRange = 0.45;
    cell.alphaSpeed = -0.13;
    cell.color = WQExternalColor(102, 246, 162).CGColor;

    CAEmitterLayer *emitter = [CAEmitterLayer layer];
    emitter.emitterShape = kCAEmitterLayerLine;
    emitter.emitterMode = kCAEmitterLayerSurface;
    emitter.renderMode = kCAEmitterLayerUnordered;
    emitter.emitterCells = @[cell];
    emitter.birthRate = 1.0;
    emitter.opacity = 0.58;
    return emitter;
}

- (UIScrollView *)newScrollViewWithStack:(UIStackView **)stackOut
{
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    scroll.backgroundColor = UIColor.clearColor;
    [self.view addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 18;
    stack.layoutMargins = UIEdgeInsetsMake(32, 24, 42, 24);
    stack.layoutMarginsRelativeArrangement = YES;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
    ]];
    if (stackOut) *stackOut = stack;
    return scroll;
}

- (void)showLoginScreen
{
    self.apiKey = nil;
    self.functions = @[];
    self.patchFunction = nil;
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
    [self clearContent];

    UIImageView *wallpaper = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"LoginBackground"]];
    wallpaper.translatesAutoresizingMaskIntoConstraints = NO;
    wallpaper.contentMode = UIViewContentModeScaleAspectFill;
    wallpaper.clipsToBounds = YES;
    wallpaper.userInteractionEnabled = NO;
    [self.view addSubview:wallpaper];
    [NSLayoutConstraint activateConstraints:@[
        [wallpaper.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [wallpaper.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [wallpaper.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [wallpaper.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    UIView *shade = [UIView new];
    shade.translatesAutoresizingMaskIntoConstraints = NO;
    shade.backgroundColor = [UIColor colorWithWhite:0.015 alpha:0.24];
    shade.userInteractionEnabled = NO;
    [self.view addSubview:shade];
    [NSLayoutConstraint activateConstraints:@[
        [shade.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [shade.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [shade.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [shade.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    self.loginParticlesDownLayer = [self newLoginParticleLayerGoingUp:NO];
    self.loginParticlesUpLayer = [self newLoginParticleLayerGoingUp:YES];
    [self.view.layer addSublayer:self.loginParticlesDownLayer];
    [self.view.layer addSublayer:self.loginParticlesUpLayer];

    UIView *glow = [self backgroundGlow];
    [self.view addSubview:glow];
    [NSLayoutConstraint activateConstraints:@[
        [glow.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [glow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [glow.widthAnchor constraintEqualToConstant:420],
        [glow.heightAnchor constraintEqualToConstant:380],
    ]];

    UIStackView *stack = nil;
    [self newScrollViewWithStack:&stack];
    stack.alignment = UIStackViewAlignmentFill;
    UIView *topSpace = [UIView new];
    [topSpace.heightAnchor constraintEqualToConstant:78].active = YES;
    [stack addArrangedSubview:topSpace];
    [stack addArrangedSubview:[self brandViewWithVIP:YES]];
    UIView *space = [UIView new];
    [space.heightAnchor constraintEqualToConstant:28].active = YES;
    [stack addArrangedSubview:space];

    self.keyField = [UITextField new];
    self.keyField.translatesAutoresizingMaskIntoConstraints = NO;
    self.keyField.backgroundColor = WQExternalColor(19, 22, 31);
    self.keyField.textColor = WQExternalColor(240, 241, 247);
    self.keyField.tintColor = WQExternalColor(102, 246, 162);
    self.keyField.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightMedium];
    self.keyField.placeholder = WQLocalized(@"Insira sua Key");
    self.keyField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:self.keyField.placeholder attributes:@{
        NSForegroundColorAttributeName: WQExternalColor(126, 130, 145),
        NSFontAttributeName: [UIFont systemFontOfSize:14 weight:UIFontWeightRegular],
    }];
    self.keyField.secureTextEntry = YES;
    self.keyField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.keyField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.keyField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.keyField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.keyField.returnKeyType = UIReturnKeyGo;
    self.keyField.delegate = self;
    self.keyField.layer.cornerRadius = 14;
    self.keyField.layer.borderWidth = 1;
    self.keyField.layer.borderColor = WQExternalColor(67, 58, 91).CGColor;
    UIView *leftPad = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 15, 1)];
    self.keyField.leftView = leftPad;
    self.keyField.leftViewMode = UITextFieldViewModeAlways;
    [self.keyField.heightAnchor constraintEqualToConstant:54].active = YES;
    [stack addArrangedSubview:self.keyField];

    self.loginMessageLabel = [UILabel new];
    self.loginMessageLabel.numberOfLines = 0;
    self.loginMessageLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.loginMessageLabel.textColor = WQExternalColor(255, 115, 133);
    self.loginMessageLabel.hidden = YES;
    [stack addArrangedSubview:self.loginMessageLabel];

    UIButton *enter = [self primaryButtonWithTitle:WQLocalized(@"ENTRAR")];
    [enter addTarget:self action:@selector(submitKey) forControlEvents:UIControlEventTouchUpInside];
    [enter.heightAnchor constraintEqualToConstant:54].active = YES;
    [stack addArrangedSubview:enter];
    UIView *bottomSpace = [UIView new];
    [bottomSpace.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
    [stack addArrangedSubview:bottomSpace];
}

- (void)showDashboardScreen
{
    [self clearContent];
    self.view.backgroundColor = WQExternalColor(9, 11, 17);
    UIView *glow = [self backgroundGlow];
    [self.view addSubview:glow];
    [NSLayoutConstraint activateConstraints:@[
        [glow.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [glow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [glow.widthAnchor constraintEqualToConstant:420],
        [glow.heightAnchor constraintEqualToConstant:380],
    ]];

    UIStackView *stack = nil;
    [self newScrollViewWithStack:&stack];
    self.dashboardStack = stack;
    stack.spacing = 14;

    UIView *brand = [self brandViewWithVIP:NO];
    [stack addArrangedSubview:brand];
    self.connectionLabel = [UILabel new];
    if (self.apiKey.length) {
        self.connectionLabel.text = self.loading ? WQLocalized(@"SINCRONIZANDO") : WQLocalized(@"ONLINE");
        self.connectionLabel.textColor = WQExternalColor(118, 229, 161);
    } else {
        self.connectionLabel.text = WQLocalized(@"SEM KEY");
        self.connectionLabel.textColor = WQExternalColor(255, 190, 112);
    }
    self.connectionLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold];
    self.connectionLabel.textAlignment = NSTextAlignmentCenter;
    [stack addArrangedSubview:self.connectionLabel];

    self.updateLabel = [UILabel new];
    self.updateLabel.numberOfLines = 0;
    self.updateLabel.textAlignment = NSTextAlignmentCenter;
    self.updateLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.updateLabel.textColor = WQExternalColor(195, 168, 255);
    self.updateLabel.hidden = YES;
    [stack addArrangedSubview:self.updateLabel];

    [self rebuildDashboardCards];
}

- (void)rebuildDashboardCards
{
    if (!self.dashboardStack) return;
    NSArray<UIView *> *old = [self.dashboardStack.arrangedSubviews copy];
    for (UIView *view in old) {
        [self.dashboardStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }

    [self.dashboardStack addArrangedSubview:[self brandViewWithVIP:NO]];
    if (!self.connectionLabel) {
        self.connectionLabel = [UILabel new];
        self.connectionLabel.textAlignment = NSTextAlignmentCenter;
        self.connectionLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold];
        [self.dashboardStack addArrangedSubview:self.connectionLabel];
    } else {
        [self.dashboardStack addArrangedSubview:self.connectionLabel];
    }
    if (self.updateLabel) [self.dashboardStack addArrangedSubview:self.updateLabel];

    // Optional Key entry: login screen is no longer forced at launch.
    if (self.apiKey.length) {
        UILabel *keyStatus = [self smallStatusLabel:WQLocalized(@"KEY AUTORIZADA") color:WQExternalColor(118, 229, 161)];
        [self.dashboardStack addArrangedSubview:keyStatus];
        UIButton *logoutButton = [self secondaryButtonWithTitle:WQLocalized(@"SAIR / TROCAR KEY")];
        logoutButton.enabled = !self.working && !self.loading;
        logoutButton.alpha = logoutButton.enabled ? 1.0 : 0.48;
        [logoutButton addTarget:self action:@selector(logoutAndShowLogin) forControlEvents:UIControlEventTouchUpInside];
        [self.dashboardStack addArrangedSubview:logoutButton];
    } else {
        UILabel *keyHint = [self smallStatusLabel:WQLocalized(@"Sem Key — funções do servidor ficam indisponíveis.") color:WQExternalColor(255, 190, 112)];
        keyHint.numberOfLines = 0;
        [self.dashboardStack addArrangedSubview:keyHint];
        UIButton *loginButton = [self secondaryButtonWithTitle:WQLocalized(@"INFORMAR KEY")];
        loginButton.enabled = !self.working && !self.loading;
        loginButton.alpha = loginButton.enabled ? 1.0 : 0.48;
        [loginButton addTarget:self action:@selector(showLoginScreen) forControlEvents:UIControlEventTouchUpInside];
        [self.dashboardStack addArrangedSubview:loginButton];
    }

    NSString *folderName = [NSUserDefaults.standardUserDefaults stringForKey:kWQExternalFolderNameKey];
    NSString *folderText = self.folderAccessIssue.length ? self.folderAccessIssue : folderName.length
        ? [NSString stringWithFormat:WQLocalized(@"PASTA AUTORIZADA · %@"), folderName]
        : WQLocalized(@"ESCOLHA UMA PASTA NO APP ARQUIVOS PARA APLICAR FUNÇÕES");
    UILabel *folderStatus = [self smallStatusLabel:folderText color:(folderName.length && !self.folderAccessIssue.length) ? WQExternalColor(118, 229, 161) : WQExternalColor(255, 190, 112)];
    folderStatus.numberOfLines = 0;
    [self.dashboardStack addArrangedSubview:folderStatus];
    UIButton *folderButton = [self secondaryButtonWithTitle:(folderName.length && !self.folderAccessIssue.length) ? WQLocalized(@"ALTERAR PASTA") : WQLocalized(@"ESCOLHER PASTA")];
    folderButton.enabled = !self.working && !self.loading;
    folderButton.alpha = folderButton.enabled ? 1.0 : 0.48;
    [folderButton addTarget:self action:@selector(chooseDestinationFolder) forControlEvents:UIControlEventTouchUpInside];
    [self.dashboardStack addArrangedSubview:folderButton];

    if (self.patchFunction) {
        [self.dashboardStack addArrangedSubview:[self cardForFunction:self.patchFunction isPatch:YES index:0]];
    } else {
        [self.dashboardStack addArrangedSubview:[self unavailablePatchCard]];
    }

    if (self.patchConfigurationError) {
        UILabel *warning = [self smallStatusLabel:WQLocalized(@"Há mais de uma função chamada PATCH. Mantenha somente uma.") color:WQExternalColor(255, 168, 103)];
        warning.numberOfLines = 0;
        [self.dashboardStack addArrangedSubview:warning];
    }

    if (self.functions.count == 0) {
        UILabel *empty = [self smallStatusLabel:(self.loading ? WQLocalized(@"Carregando funções…") : WQLocalized(@"Nenhuma função publicada no momento."))
                                           color:WQExternalColor(151, 157, 173)];
        empty.numberOfLines = 0;
        [self.dashboardStack addArrangedSubview:empty];
    } else {
        for (NSUInteger index = 0; index < self.functions.count; index++) {
            [self.dashboardStack addArrangedSubview:[self cardForFunction:self.functions[index] isPatch:NO index:index]];
        }
    }

    if (self.loading) {
        UILabel *sync = [self smallStatusLabel:WQLocalized(@"Atualizando catálogo do servidor…") color:WQExternalColor(151, 157, 173)];
        [self.dashboardStack addArrangedSubview:sync];
    }
}

- (UILabel *)smallStatusLabel:(NSString *)text color:(UIColor *)color
{
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = color;
    label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

- (UIView *)unavailablePatchCard
{
    UIView *card = [self cardBaseWithBorder:WQExternalColor(65, 60, 79)];
    UILabel *title = [self cardTitle:WQLocalized(@"PATCH")];
    UILabel *description = [self cardDescription:(self.patchConfigurationError ? WQLocalized(@"Configuração PATCH duplicada no servidor.") : WQLocalized(@"PATCH desativado pelo administrador."))];
    UILabel *state = [self smallStatusLabel:WQLocalized(@"INDISPONÍVEL") color:WQExternalColor(150, 145, 163)];
    UIButton *button = [self secondaryButtonWithTitle:WQLocalized(@"PATCH")];
    button.enabled = NO;
    button.alpha = 0.45;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[title, description, state, button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:17],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-17],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:17],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-17],
    ]];
    return card;
}

- (UIView *)cardForFunction:(NSDictionary *)function isPatch:(BOOL)isPatch index:(NSUInteger)index
{
    NSString *identifier = WQExternalString(function[@"id"]);
    NSString *stateText = self.operationStates[identifier] ?: WQLocalized(@"DISPONÍVEL");
    UIColor *accent = isPatch ? WQExternalColor(175, 113, 255) : WQExternalColor(90, 227, 145);
    UIView *card = [self cardBaseWithBorder:[accent colorWithAlphaComponent:0.52]];
    UILabel *title = [self cardTitle:isPatch ? WQLocalized(@"PATCH") : WQExternalString(function[@"name"])];
    UILabel *description = [self cardDescription:WQExternalString(function[@"description"]).length ? WQExternalString(function[@"description"]) : WQLocalized(@"Sem descrição.")];
    UILabel *state = [self smallStatusLabel:stateText color:[stateText hasPrefix:WQLocalized(@"FALHA")] ? WQExternalColor(255, 122, 135) : accent];
    state.textAlignment = NSTextAlignmentLeft;
    NSString *fileName = WQExternalString(function[@"fileName"]);
    NSNumber *version = [function[@"version"] isKindOfClass:NSNumber.class] ? function[@"version"] : @0;
    UILabel *metadata = [self smallStatusLabel:[NSString stringWithFormat:@"%@ · v%@", fileName, version] color:WQExternalColor(130, 136, 153)];
    metadata.textAlignment = NSTextAlignmentLeft;

    UIButton *button = [self secondaryButtonWithTitle:isPatch ? WQLocalized(@"PATCH") : WQLocalized(@"EXECUTAR")];
    button.tag = isPatch ? kWQExternalPatchButtonTag : (NSInteger)index;
    button.enabled = !self.working && !self.loading;
    button.alpha = button.enabled ? 1.0 : 0.48;
    [button addTarget:self action:@selector(executeFunction:) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[title, description, state, metadata, button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:17],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-17],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:17],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-17],
    ]];
    return card;
}

- (UIView *)cardBaseWithBorder:(UIColor *)border
{
    UIView *card = [UIView new];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = WQExternalColor(18, 21, 30);
    card.layer.cornerRadius = 18;
    card.layer.borderWidth = 1;
    card.layer.borderColor = border.CGColor;
    return card;
}

- (UILabel *)cardTitle:(NSString *)text
{
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = WQExternalColor(243, 243, 249);
    label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    label.numberOfLines = 1;
    return label;
}

- (UILabel *)cardDescription:(NSString *)text
{
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = WQExternalColor(173, 178, 193);
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    label.numberOfLines = 0;
    return label;
}

- (UIButton *)secondaryButtonWithTitle:(NSString *)title
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    button.backgroundColor = WQExternalColor(28, 42, 38);
    button.layer.cornerRadius = 12;
    button.layer.borderWidth = 1;
    button.layer.borderColor = WQExternalColor(85, 194, 130).CGColor;
    button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:WQExternalColor(128, 244, 169) forState:UIControlStateNormal];
    [button.heightAnchor constraintEqualToConstant:46].active = YES;
    return button;
}

#pragma mark - Login

- (void)submitKey
{
    [self.keyField resignFirstResponder];
    NSString *key = [self.keyField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!key.length) {
        self.loginMessageLabel.text = WQLocalized(@"Informe sua Key.");
        self.loginMessageLabel.hidden = NO;
        return;
    }
    self.loginMessageLabel.hidden = YES;
    self.loading = YES;
    [self setLoginButtonEnabled:NO];
    NSDictionary *body = @{ @"client": @"EXTERNAL Allan IOS" };
    [self requestPath:@"/auth/verify" method:@"POST" apiKey:key body:body completion:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        self.loading = NO;
        [self setLoginButtonEnabled:YES];
        NSDictionary *json = [self jsonDictionary:data];
        if (error || response.statusCode != 200 || ![json[@"authenticated"] boolValue]) {
            self.loginMessageLabel.text = WQExternalServerError(data, error.localizedDescription ?: WQLocalized(@"Key inválida ou servidor indisponível."));
            self.loginMessageLabel.hidden = NO;
            return;
        }
        // The Key stays in memory only. A fresh app launch always returns to login.
        self.apiKey = key;
        self.functions = @[];
        self.patchFunction = nil;
        self.operationStates = [NSMutableDictionary dictionary];
        self.operationVersions = [NSMutableDictionary dictionary];
        [self showDashboardScreen];
        [self refreshCatalog];
        [self checkForOnlineUpdate];
        [self startRefreshTimer];
    }];
}

- (void)setLoginButtonEnabled:(BOOL)enabled
{
    for (UIView *view in self.view.subviews) {
        if (![view isKindOfClass:UIScrollView.class]) continue;
        for (UIView *child in ((UIScrollView *)view).subviews) {
            if (![child isKindOfClass:UIStackView.class]) continue;
            for (UIView *arranged in ((UIStackView *)child).arrangedSubviews) {
                if (![arranged isKindOfClass:UIButton.class]) continue;
                UIButton *button = (UIButton *)arranged;
                button.enabled = enabled;
                button.alpha = enabled ? 1.0 : 0.58;
                [button setTitle:enabled ? WQLocalized(@"ENTRAR") : WQLocalized(@"CONECTANDO") forState:UIControlStateNormal];
            }
        }
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    if (textField == self.keyField) [self submitKey];
    return YES;
}

#pragma mark - Server requests

- (void)requestPath:(NSString *)path method:(NSString *)method apiKey:(NSString *)apiKey body:(NSDictionary *)body
         completion:(void (^)(NSData *_Nullable, NSHTTPURLResponse *_Nullable, NSError *_Nullable))completion
{
    NSURL *url = [NSURL URLWithString:[kWQExternalAPIBaseURL stringByAppendingString:path]];
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"]) {
        NSError *error = [NSError errorWithDomain:@"EXTERNAL" code:1 userInfo:@{NSLocalizedDescriptionKey: WQLocalized(@"Endereço seguro do servidor inválido.")}];
        completion(nil, nil, error);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0];
    request.HTTPMethod = method;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"no-store" forHTTPHeaderField:@"Cache-Control"];
    if (apiKey.length) [request setValue:[@"Bearer " stringByAppendingString:apiKey] forHTTPHeaderField:@"Authorization"];
    if (body) {
        request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (http.statusCode == 401 && apiKey.length && [apiKey isEqualToString:self.apiKey]) [self returnToLoginForRevokedKey];
            if (completion) completion(data, http, error);
        });
    }];
    [task resume];
}

- (void)downloadPayloadAtURL:(NSString *)urlString completion:(void (^)(NSData *_Nullable, NSError *_Nullable))completion
{
    NSURLComponents *components = [NSURLComponents componentsWithString:urlString ?: @""];
    if (![components.scheme.lowercaseString isEqualToString:@"https"] || !components.host.length || components.user.length || components.password.length) {
        NSError *error = [NSError errorWithDomain:@"EXTERNAL" code:2 userInfo:@{NSLocalizedDescriptionKey: WQLocalized(@"O link temporário não é HTTPS válido.")}];
        completion(nil, error);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:components.URL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:45.0];
    request.HTTPMethod = @"GET";
    [request setValue:@"no-store" forHTTPHeaderField:@"Cache-Control"];
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        BOOL finalURLSecure = [http.URL.scheme.lowercaseString isEqualToString:@"https"];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) { completion(nil, error); return; }
            if (!finalURLSecure || http.statusCode < 200 || http.statusCode >= 300) {
                NSString *message = [NSString stringWithFormat:WQLocalized(@"Download falhou (HTTP %ld)."), (long)http.statusCode];
                completion(nil, [NSError errorWithDomain:@"EXTERNAL" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: message}]);
                return;
            }
            completion(data, nil);
        });
    }];
    [task resume];
}

- (NSDictionary *)jsonDictionary:(NSData *)data
{
    if (!data.length) return @{};
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [json isKindOfClass:NSDictionary.class] ? json : @{};
}

- (void)returnToLoginForRevokedKey
{
    if (!self.apiKey.length) return;
    self.apiKey = nil;
    self.loading = NO;
    self.working = NO;
    self.dashboardStack = nil;
    [self showLoginScreen];
    self.loginMessageLabel.text = WQLocalized(@"A Key foi revogada ou não está mais autorizada.");
    self.loginMessageLabel.hidden = NO;
}

- (void)logoutAndShowLogin
{
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
    self.apiKey = nil;
    self.functions = @[];
    self.patchFunction = nil;
    self.loading = NO;
    self.working = NO;
    self.dashboardStack = nil;
    [self showLoginScreen];
}

#pragma mark - Live catalog and updates

- (void)startRefreshTimer
{
    [self.refreshTimer invalidate];
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:30.0 target:self selector:@selector(refreshCatalog)
                                                       userInfo:nil repeats:YES];
}

- (void)refreshCatalog
{
    if (!self.apiKey.length || self.loading || self.working) return;
    self.loading = YES;
    if (self.connectionLabel) self.connectionLabel.text = WQLocalized(@"SINCRONIZANDO");
    [self rebuildDashboardCards];
    [self requestPath:@"/functions" method:@"GET" apiKey:self.apiKey body:nil completion:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        self.loading = NO;
        if (self.apiKey.length == 0) return;
        if (error || response.statusCode != 200) {
            if (self.connectionLabel) {
                self.connectionLabel.text = WQExternalServerError(data, WQLocalized(@"SERVIDOR OFFLINE · tentando novamente"));
                self.connectionLabel.textColor = WQExternalColor(255, 153, 111);
            }
            [self rebuildDashboardCards];
            return;
        }
        NSDictionary *json = [self jsonDictionary:data];
        NSArray *rawFunctions = [json[@"functions"] isKindOfClass:NSArray.class] ? json[@"functions"] : nil;
        if (!rawFunctions) {
            if (self.connectionLabel) self.connectionLabel.text = WQLocalized(@"RESPOSTA INVÁLIDA DO SERVIDOR");
            [self rebuildDashboardCards];
            return;
        }
        NSMutableArray<NSDictionary *> *normal = [NSMutableArray array];
        NSMutableArray<NSDictionary *> *patches = [NSMutableArray array];
        for (id raw in rawFunctions) {
            if (![raw isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *function = raw;
            NSString *name = [WQExternalString(function[@"name"]) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if ([name caseInsensitiveCompare:@"PATCH"] == NSOrderedSame) [patches addObject:function];
            else [normal addObject:function];
        }
        self.patchConfigurationError = patches.count > 1;
        self.patchFunction = patches.count == 1 ? patches.firstObject : nil;
        self.functions = normal;
        NSMutableDictionary<NSString *, NSNumber *> *versions = [NSMutableDictionary dictionary];
        NSMutableDictionary<NSString *, NSString *> *retainedStates = [NSMutableDictionary dictionary];
        for (NSDictionary *function in [normal arrayByAddingObjectsFromArray:patches]) {
            NSString *identifier = WQExternalString(function[@"id"]);
            if (!identifier.length) continue;
            NSNumber *version = [function[@"version"] respondsToSelector:@selector(integerValue)]
                ? @([function[@"version"] integerValue]) : @0;
            versions[identifier] = version;
            if ([self.operationVersions[identifier] isEqual:version] && self.operationStates[identifier])
                retainedStates[identifier] = self.operationStates[identifier];
        }
        self.operationVersions = versions;
        self.operationStates = retainedStates;
        self.connectionLabel.text = WQLocalized(@"ONLINE · CATÁLOGO ATUALIZADO");
        self.connectionLabel.textColor = WQExternalColor(118, 229, 161);
        [self rebuildDashboardCards];
    }];
}

- (void)checkForOnlineUpdate
{
    if (!self.apiKey.length) return;
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.0.0";
    NSString *escaped = [version stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet] ?: @"0.0.0";
    NSString *path = [NSString stringWithFormat:@"/update?currentVersion=%@", escaped];
    [self requestPath:path method:@"GET" apiKey:self.apiKey body:nil completion:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (error || response.statusCode != 200 || !self.apiKey.length) return;
        NSDictionary *json = [self jsonDictionary:data];
        if (![json[@"updateAvailable"] boolValue]) {
            self.updateLabel.hidden = YES;
            self.distributionURL = nil;
            [self rebuildDashboardCards];
            return;
        }
        NSDictionary *release = [json[@"release"] isKindOfClass:NSDictionary.class] ? json[@"release"] : @{};
        NSString *releaseVersion = WQExternalString(release[@"version"]);
        NSString *notes = WQExternalString(release[@"notes"]);
        self.distributionURL = WQExternalString(release[@"distributionUrl"]);
        self.updateLabel.text = [NSString stringWithFormat:WQLocalized(@"ATUALIZAÇÃO %@ DISPONÍVEL · toque para abrir o link de instalação"), releaseVersion];
        self.updateLabel.hidden = NO;
        self.updateLabel.userInteractionEnabled = self.distributionURL.length > 0;
        [self.updateLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openOnlineUpdate)]];
        if (notes.length) self.updateLabel.accessibilityHint = notes;
        [self rebuildDashboardCards];
    }];
}

- (void)openOnlineUpdate
{
    NSURLComponents *components = [NSURLComponents componentsWithString:self.distributionURL ?: @""];
    if (![components.scheme.lowercaseString isEqualToString:@"https"] || !components.URL) return;
    [UIApplication.sharedApplication openURL:components.URL options:@{} completionHandler:nil];
}

#pragma mark - Apply from server

- (void)executeFunction:(UIButton *)sender
{
    if (self.working || !self.apiKey.length) return;
    NSDictionary *function = nil;
    if (sender.tag == kWQExternalPatchButtonTag) {
        function = self.patchFunction;
    } else if (sender.tag >= 0 && (NSUInteger)sender.tag < self.functions.count) {
        function = self.functions[(NSUInteger)sender.tag];
    }
    if (!function) return;
    [self applyFunction:function];
}

- (void)applyFunction:(NSDictionary *)selectedFunction
{
    NSString *functionID = WQExternalString(selectedFunction[@"id"]);
    if (!functionID.length) return;
    NSError *folderError = nil;
    NSURL *folderURL = [self resolvedDestinationFolderWithError:&folderError];
    BOOL scoped = folderURL && [folderURL startAccessingSecurityScopedResource];
    __block BOOL folderIsDirectory = NO;
    __block NSError *probeError = nil;
    if (scoped) {
        NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
        [coordinator coordinateReadingItemAtURL:folderURL options:NSFileCoordinatorReadingWithoutChanges
                                          error:&probeError byAccessor:^(NSURL *readURL) {
            NSNumber *isDirectory = nil;
            NSError *resourceError = nil;
            if ([readURL getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:&resourceError] && isDirectory.boolValue)
                folderIsDirectory = YES;
            else if (resourceError) probeError = resourceError;
        }];
        [folderURL stopAccessingSecurityScopedResource];
    }
    wq_log(@"external patch request: function_id=%@ function_name=%@ folder_url=%@ folder_scope_started=%@ folder_is_directory=%@ probe_error_domain=%@ probe_error_code=%ld probe_error=%@",
           functionID, WQExternalString(selectedFunction[@"name"]), folderURL.absoluteString ?: @"none",
           scoped ? @"yes" : @"no", folderIsDirectory ? @"yes" : @"no",
           probeError.domain ?: folderError.domain ?: @"none", (long)(probeError ?: folderError).code,
           probeError.localizedDescription ?: folderError.localizedDescription ?: @"none");
    if (!folderURL || !scoped || !folderIsDirectory || probeError) {
        if (folderURL && !scoped) {
            [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderBookmarkKey];
            [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderNameKey];
        }
        self.pendingFolderFunction = selectedFunction;
        [self presentDestinationFolderPicker];
        return;
    }
    self.working = YES;
    self.operationStates[functionID] = WQLocalized(@"PREPARANDO…");
    [self rebuildDashboardCards];

    NSInteger fallbackVersion = [selectedFunction[@"version"] respondsToSelector:@selector(integerValue)] ? [selectedFunction[@"version"] integerValue] : 1;
    NSString *preparePath = [NSString stringWithFormat:@"/functions/%@/prepare", functionID];
    [self requestPath:preparePath method:@"GET" apiKey:self.apiKey body:nil completion:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (error || response.statusCode != 200) {
            NSString *message = WQExternalServerError(data, error.localizedDescription ?: WQLocalized(@"Não foi possível preparar a função."));
            wq_log(@"external patch prepare: function_id=%@ http_status=%ld network_error_domain=%@ network_error_code=%ld message=%@",
                   functionID, (long)response.statusCode, error.domain ?: @"none", (long)error.code, message);
            [self finishApplicationForFunction:selectedFunction version:fallbackVersion success:NO message:message];
            return;
        }
        NSDictionary *manifest = [self jsonDictionary:data];
        NSString *manifestID = WQExternalString(manifest[@"id"]);
        NSString *directory = WQExternalString(manifest[@"destinationPath"]);
        NSString *fileName = WQExternalString(manifest[@"fileName"]);
        NSString *hash = [WQExternalString(manifest[@"sha256"]) lowercaseString];
        NSString *downloadURL = WQExternalString(manifest[@"downloadUrl"]);
        NSNumber *size = [manifest[@"sizeBytes"] isKindOfClass:NSNumber.class] ? manifest[@"sizeBytes"] : nil;
        NSInteger version = [manifest[@"version"] respondsToSelector:@selector(integerValue)] ? [manifest[@"version"] integerValue] : fallbackVersion;
        wq_log(@"external patch manifest: function_id=%@ server_destination=%@ destination_kind=%@ file_name=%@ version=%ld size_bytes=%@ download_url_present=%@",
               functionID, directory, [directory hasPrefix:@"/"] ? @"absolute (not allowed)" : @"relative",
               fileName, (long)version, size ?: @"missing", downloadURL.length ? @"yes" : @"no");
        if (![manifestID isEqualToString:functionID] || version < 1 || !size || size.unsignedIntegerValue == 0 ||
            size.unsignedIntegerValue > kWQExternalMaximumPayloadBytes || hash.length != CC_SHA256_DIGEST_LENGTH * 2 ||
            [hash rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet]].location != NSNotFound ||
            !WQExternalValidDestination(directory, fileName) || downloadURL.length == 0) {
            wq_log(@"external patch manifest: validation=FAILED function_id_match=%@ destination_valid=%@ hash_length=%lu",
                   [manifestID isEqualToString:functionID] ? @"yes" : @"no", WQExternalValidDestination(directory, fileName) ? @"yes" : @"no", (unsigned long)hash.length);
            [self finishApplicationForFunction:selectedFunction version:version success:NO message:WQLocalized(@"Manifesto inválido ou incompatível.")];
            return;
        }
        [self.operationStates setObject:WQLocalized(@"BAIXANDO E VALIDANDO…") forKey:functionID];
        [self rebuildDashboardCards];
        [self downloadPayloadAtURL:downloadURL completion:^(NSData *payload, NSError *downloadError) {
            if (downloadError || !payload) {
                wq_log(@"external patch download: function_id=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                       functionID, downloadError.domain ?: @"none", (long)downloadError.code,
                       downloadError.localizedDescription ?: @"empty response");
                [self finishApplicationForFunction:selectedFunction version:version success:NO
                                           message:downloadError.localizedDescription ?: WQLocalized(@"Download do arquivo falhou.")];
                return;
            }
            if (payload.length != size.unsignedIntegerValue || payload.length > kWQExternalMaximumPayloadBytes ||
                ![[WQExternalSHA256(payload) lowercaseString] isEqualToString:hash]) {
                wq_log(@"external patch payload: function_id=%@ result=REJECTED actual_bytes=%lu expected_bytes=%lu maximum_bytes=%lu hash_matches=%@",
                       functionID, (unsigned long)payload.length, (unsigned long)size.unsignedIntegerValue,
                       (unsigned long)kWQExternalMaximumPayloadBytes,
                       [[WQExternalSHA256(payload) lowercaseString] isEqualToString:hash] ? @"yes" : @"no");
                [self finishApplicationForFunction:selectedFunction version:version success:NO
                                           message:WQLocalized(@"O tamanho ou SHA-256 do arquivo não corresponde ao manifesto do servidor.")];
                return;
            }
            [self applyPayload:payload fileName:fileName destinationDirectory:directory
                      function:selectedFunction version:version];
        }];
    }];
}

- (void)applyPayload:(NSData *)payload fileName:(NSString *)fileName destinationDirectory:(NSString *)directory
          function:(NSDictionary *)function version:(NSInteger)version
{
    wq_log(@"external patch apply: function_id=%@ destination_requested_relative=%@ file_name=%@ payload_bytes=%lu",
           WQExternalString(function[@"id"]), directory, fileName, (unsigned long)payload.length);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSString *message = nil;
            BOOL success = NO;
            NSError *accessError = nil;
            NSURL *folderURL = [self resolvedDestinationFolderWithError:&accessError];
            BOOL scoped = folderURL && [folderURL startAccessingSecurityScopedResource];
            if (!folderURL || !scoped) {
                message = accessError.localizedDescription ?: WQLocalized(@"A autorização da pasta expirou. Escolha novamente uma pasta no app Arquivos.");
                wq_log(@"external patch apply: access=DENIED folder_url=%@ reason_domain=%@ reason_code=%ld reason=%@",
                       folderURL.absoluteString ?: @"none", accessError.domain ?: @"none", (long)accessError.code, message);
                if (folderURL && !scoped) {
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderBookmarkKey];
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:kWQExternalFolderNameKey];
                }
            } else {
                NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
                NSError *coordinationError = nil;
                __block NSString *operationMessage = nil;
                __block BOOL operationSucceeded = NO;
                [coordinator coordinateWritingItemAtURL:folderURL options:NSFileCoordinatorWritingForMerging
                                                   error:&coordinationError byAccessor:^(NSURL *coordinatedFolderURL) {
                    NSFileManager *fm = NSFileManager.defaultManager;
                    NSURL *directoryURL = coordinatedFolderURL;
                    wq_log(@"external patch coordinate: root_url=%@ requested_relative=%@", coordinatedFolderURL.absoluteString ?: @"none", directory);
                    if (![directory isEqualToString:@"."]) {
                        for (NSString *component in [directory componentsSeparatedByString:@"/"]) {
                            directoryURL = [directoryURL URLByAppendingPathComponent:component isDirectory:YES];
                            NSNumber *componentIsSymlink = nil;
                            [directoryURL getResourceValue:&componentIsSymlink forKey:NSURLIsSymbolicLinkKey error:nil];
                            if (componentIsSymlink.boolValue) {
                                operationMessage = WQLocalized(@"O destino contém um link simbólico e não será alterado.");
                                wq_log(@"external patch locate: relative_component=%@ result=REJECTED_SYMLINK url=%@", component, directoryURL.absoluteString ?: @"none");
                                return;
                            }
                        }
                    }
                    NSError *localError = nil;
                    if (![fm createDirectoryAtURL:directoryURL withIntermediateDirectories:YES attributes:nil error:&localError]) {
                        operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível criar o subdiretório dentro da pasta autorizada.");
                        wq_log(@"external patch locate: requested_relative=%@ resolved_url=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                               directory, directoryURL.absoluteString ?: @"none", localError.domain ?: @"none", (long)localError.code, operationMessage);
                        return;
                    }
                    NSURL *targetURL = [directoryURL URLByAppendingPathComponent:fileName isDirectory:NO];
                    wq_log(@"external patch locate: requested_relative=%@ resolved_directory=%@ resolved_target=%@ directory_exists=yes",
                           directory, directoryURL.absoluteString ?: @"none", targetURL.absoluteString ?: @"none");
                    NSNumber *targetIsSymlink = nil;
                    [targetURL getResourceValue:&targetIsSymlink forKey:NSURLIsSymbolicLinkKey error:nil];
                    if (targetIsSymlink.boolValue) {
                        operationMessage = WQLocalized(@"O destino é um link simbólico e não será alterado.");
                        wq_log(@"external patch locate: target=%@ result=REJECTED_SYMLINK", targetURL.absoluteString ?: @"none");
                        return;
                    }
                    BOOL isDirectory = NO;
                    BOOL exists = [fm fileExistsAtPath:targetURL.path isDirectory:&isDirectory];
                    if (exists && isDirectory) {
                        operationMessage = WQLocalized(@"O destino já existe e é uma pasta, não um arquivo.");
                        wq_log(@"external patch locate: target=%@ result=IS_DIRECTORY", targetURL.absoluteString ?: @"none");
                        return;
                    }
                    if (exists) {
                        NSData *previous = [NSData dataWithContentsOfURL:targetURL options:NSDataReadingMappedIfSafe error:&localError];
                        if (!previous) {
                            operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível criar um backup do arquivo existente; nada foi sobrescrito.");
                            wq_log(@"external patch backup: target=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                                   targetURL.absoluteString ?: @"none", localError.domain ?: @"none", (long)localError.code, operationMessage);
                            return;
                        }
                        NSURL *documents = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
                        NSURL *backupDirectory = [documents URLByAppendingPathComponent:@"EXTERNAL Backups" isDirectory:YES];
                        if (![fm createDirectoryAtURL:backupDirectory withIntermediateDirectories:YES attributes:nil error:&localError]) {
                            operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível preparar o backup; nada foi sobrescrito.");
                            wq_log(@"external patch backup: backup_directory=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                                   backupDirectory.absoluteString ?: @"none", localError.domain ?: @"none", (long)localError.code, operationMessage);
                            return;
                        }
                        NSString *backupName = [NSString stringWithFormat:@"%@-%@.bak", NSUUID.UUID.UUIDString, fileName];
                        NSURL *backupURL = [backupDirectory URLByAppendingPathComponent:backupName isDirectory:NO];
                        if (![previous writeToURL:backupURL options:NSDataWritingAtomic error:&localError]) {
                            operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível salvar o backup; nada foi sobrescrito.");
                            wq_log(@"external patch backup: backup_url=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                                   backupURL.absoluteString ?: @"none", localError.domain ?: @"none", (long)localError.code, operationMessage);
                            return;
                        }
                        NSDictionary *backupAttributes = [fm attributesOfItemAtPath:backupURL.path error:&localError];
                        NSData *savedBackup = backupAttributes && [backupAttributes[NSFileType] isEqualToString:NSFileTypeRegular]
                            ? [NSData dataWithContentsOfURL:backupURL options:NSDataReadingMappedIfSafe error:&localError] : nil;
                        if (!savedBackup || ![WQExternalSHA256(savedBackup) isEqualToString:WQExternalSHA256(previous)]) {
                            operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível confirmar o backup; nada foi sobrescrito.");
                            wq_log(@"external patch backup: backup_url=%@ result=VERIFY_FAILED expected_bytes=%lu actual_bytes=%lu",
                                   backupURL.absoluteString ?: @"none", (unsigned long)previous.length, (unsigned long)savedBackup.length);
                            return;
                        }
                        wq_log(@"external patch backup: backup_url=%@ result=VERIFIED bytes=%lu sha256=%@",
                               backupURL.absoluteString ?: @"none", (unsigned long)savedBackup.length, WQExternalSHA256(savedBackup));
                    }
                    if (![payload writeToURL:targetURL options:NSDataWritingAtomic error:&localError]) {
                        operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível gravar o arquivo na pasta autorizada.");
                        wq_log(@"external patch write: target=%@ result=FAILED error_domain=%@ error_code=%ld reason=%@",
                               targetURL.absoluteString ?: @"none", localError.domain ?: @"none", (long)localError.code, operationMessage);
                        return;
                    }
                    NSDictionary *writtenAttributes = [fm attributesOfItemAtPath:targetURL.path error:&localError];
                    NSData *writtenData = writtenAttributes && [writtenAttributes[NSFileType] isEqualToString:NSFileTypeRegular]
                        ? [NSData dataWithContentsOfURL:targetURL options:NSDataReadingMappedIfSafe error:&localError] : nil;
                    NSString *writtenHash = writtenData ? WQExternalSHA256(writtenData) : @"";
                    NSString *expectedHash = WQExternalSHA256(payload);
                    if (!writtenData || writtenData.length != payload.length || ![writtenHash isEqualToString:expectedHash]) {
                        operationMessage = localError.localizedDescription ?: WQLocalized(@"Não foi possível gravar o arquivo na pasta autorizada.");
                        wq_log(@"external patch readback: target=%@ result=FAILED regular_file=%@ expected_bytes=%lu actual_bytes=%lu sha256_matches=%@ error_domain=%@ error_code=%ld",
                               targetURL.absoluteString ?: @"none", writtenData ? @"yes" : @"no", (unsigned long)payload.length,
                               (unsigned long)writtenData.length, [writtenHash isEqualToString:expectedHash] ? @"yes" : @"no",
                               localError.domain ?: @"none", (long)localError.code);
                        return;
                    }
                    operationSucceeded = YES;
                    operationMessage = exists ? WQLocalized(@"Aplicado. O arquivo anterior foi salvo nos backups do EXTERNAL.")
                                              : WQLocalized(@"Arquivo criado na pasta autorizada.");
                    wq_log(@"external patch write: target=%@ result=VERIFIED_SUCCESS bytes=%lu sha256=%@ replaced_existing=%@",
                           targetURL.absoluteString ?: @"none", (unsigned long)payload.length, writtenHash, exists ? @"yes" : @"no");
                }];
                if (scoped) [folderURL stopAccessingSecurityScopedResource];
                success = operationSucceeded;
                message = operationMessage ?: coordinationError.localizedDescription ?: WQLocalized(@"O iOS não conseguiu coordenar o acesso à pasta escolhida.");
                if (!success) wq_log(@"external patch coordinate: result=FAILED error_domain=%@ error_code=%ld reason=%@",
                                     coordinationError.domain ?: @"none", (long)coordinationError.code, message);
            }
            wq_log(@"external patch result: function_id=%@ result=%@ message=%@", WQExternalString(function[@"id"]), success ? @"SUCCESS" : @"FAILED", message ?: @"none");
            dispatch_async(dispatch_get_main_queue(), ^{
                if (folderURL && !scoped) [self rebuildDashboardCards];
                [self finishApplicationForFunction:function version:version success:success
                                           message:message ?: WQLocalized(@"A operação não foi concluída.")];
            });
        }
    });
}

- (void)finishApplicationForFunction:(NSDictionary *)function version:(NSInteger)version success:(BOOL)success message:(NSString *)message
{
    NSString *functionID = WQExternalString(function[@"id"]);
    if (version < 1) version = MAX(1, [function[@"version"] integerValue]);
    NSString *status = success ? @"applied" : @"failed";
    NSString *clientVersion = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.9.32";
    NSString *safeMessage = message.length > 1000 ? [message substringToIndex:1000] : (message ?: @"");
    NSMutableDictionary *body = [@{
        @"functionId": functionID,
        @"functionVersion": @(version),
        @"status": status,
        @"clientVersion": clientVersion,
    } mutableCopy];
    if (safeMessage.length) body[@"message"] = safeMessage;
    NSString *key = self.apiKey;
    [self requestPath:@"/receipts" method:@"POST" apiKey:key body:body completion:^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        BOOL receiptSaved = !error && response.statusCode == 201 && [self jsonDictionary:data][@"accepted"] != nil;
        NSString *result = success ? WQLocalized(@"APLICADA") : [NSString stringWithFormat:WQLocalized(@"FALHA · %@"), message ?: WQLocalized(@"erro desconhecido")];
        if (success && !receiptSaved) result = WQLocalized(@"APLICADA · recibo pendente");
        else if (success && receiptSaved) result = WQLocalized(@"APLICADA · registrada no servidor");
        if (!success && !receiptSaved) result = [NSString stringWithFormat:WQLocalized(@"FALHA · %@ · não registrada no servidor"), message ?: WQLocalized(@"erro desconhecido")];
        self.operationStates[functionID] = result;
        self.working = NO;
        [self rebuildDashboardCards];
    }];
}

@end
