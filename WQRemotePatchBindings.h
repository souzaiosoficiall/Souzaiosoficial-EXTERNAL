#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Instala um arquivo remoto no App Data do aplicativo identificado por Bundle ID.
/// `directory` é relativo ao container e pode começar por /Documents/, /Library/ ou /tmp/.
/// O arquivo existente é preservado pelo mecanismo de backup do WQFiles.
BOOL wq_remote_binding_install(NSString *sourcePath,
                               NSString *bundleID,
                               NSString *directory,
                               NSString *filename,
                               NSString *_Nullable *_Nullable errorText);

NS_ASSUME_NONNULL_END
