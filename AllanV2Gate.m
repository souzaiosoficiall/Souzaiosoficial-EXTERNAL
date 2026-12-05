#import "AllanV2Gate.h"
#import <UIKit/UIKit.h>

static NSString * const AllanV2BaseURL = @"https://3105srv-uyduyjda.manus.space";
static UIColor *AllanV2Ink(void) { return [UIColor colorWithRed:0.035 green:0.055 blue:0.075 alpha:1.0]; }
static UIColor *AllanV2Emerald(void) { return [UIColor colorWithRed:0.12 green:0.82 blue:0.48 alpha:1.0]; }
static UIColor *AllanV2Muted(void) { return [UIColor colorWithRed:0.60 green:0.67 blue:0.72 alpha:1.0]; }

@interface AllanV2LoginController : UIViewController
@property(nonatomic, strong) UITextField *keyField;
@property(nonatomic, strong) UIButton *loginButton;
@property(nonatomic, strong) UILabel *message;
@property(nonatomic, strong) UIViewController *protectedRoot;
@end

static NSString *AllanV2DeviceID(void)
{
    NSString *value = UIDevice.currentDevice.identifierForVendor.UUIDString;
    return value.length ? value : NSUUID.UUID.UUIDString;
}

static UIView *AllanV2Card(void)
{
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.075];
    card.layer.cornerRadius = 22.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.13].CGColor;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    return card;
}

@implementation AllanV2LoginController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = AllanV2Ink();
    self.title = @"EXTERNAL";
    self.navigationController.navigationBar.prefersLargeTitles = NO;

    UIImageView *background = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AllanIOSLoginBackground"]];
    background.contentMode = UIViewContentModeScaleAspectFill;
    background.alpha = 0.42;
    background.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view insertSubview:background atIndex:0];

    UIImageView *logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AllanIOSLoginLogo"]];
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *brand = [UILabel new];
    brand.text = @"EXTERNAL";
    brand.font = [UIFont systemFontOfSize:31 weight:UIFontWeightBlack];
    brand.textColor = UIColor.whiteColor;
    brand.textAlignment = NSTextAlignmentCenter;

    UILabel *subtitle = [UILabel new];
    subtitle.text = @"Acesso protegido • Allan IOS";
    subtitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    subtitle.textColor = AllanV2Muted();
    subtitle.textAlignment = NSTextAlignmentCenter;

    UIView *card = AllanV2Card();
    UILabel *label = [UILabel new];
    label.text = @"ENTRAR NO EXTERNAL";
    label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    label.textColor = AllanV2Emerald();

    self.keyField = [UITextField new];
    self.keyField.placeholder = @"Digite sua KEY";
    self.keyField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Digite sua KEY" attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.58]}];
    self.keyField.textColor = UIColor.whiteColor;
    self.keyField.tintColor = AllanV2Emerald();
    self.keyField.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.keyField.layer.cornerRadius = 13;
    self.keyField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 1)];
    self.keyField.leftViewMode = UITextFieldViewModeAlways;
    self.keyField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.keyField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.keyField.secureTextEntry = YES;
    self.keyField.returnKeyType = UIReturnKeyDone;
    self.keyField.translatesAutoresizingMaskIntoConstraints = NO;

    self.loginButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.loginButton setTitle:@"Entrar" forState:UIControlStateNormal];
    [self.loginButton setTitleColor:AllanV2Ink() forState:UIControlStateNormal];
    self.loginButton.backgroundColor = AllanV2Emerald();
    self.loginButton.layer.cornerRadius = 13;
    self.loginButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    [self.loginButton addTarget:self action:@selector(login) forControlEvents:UIControlEventTouchUpInside];
    self.loginButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.message = [UILabel new];
    self.message.text = @"Digite sua KEY para continuar";
    self.message.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.message.textColor = AllanV2Muted();
    self.message.textAlignment = NSTextAlignmentCenter;
    self.message.numberOfLines = 0;

    UIStackView *inside = [[UIStackView alloc] initWithArrangedSubviews:@[label, self.keyField, self.loginButton, self.message]];
    inside.axis = UILayoutConstraintAxisVertical;
    inside.spacing = 14;
    inside.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:inside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[logo, brand, subtitle, card]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [background.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [background.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [background.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [background.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:28],
        [stack.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-28],
        [stack.centerYAnchor constraintEqualToAnchor:g.centerYAnchor constant:-110],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:g.bottomAnchor constant:-18],
        [logo.heightAnchor constraintEqualToConstant:142],
        [card.heightAnchor constraintGreaterThanOrEqualToConstant:190],
        [inside.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [inside.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20],
        [inside.topAnchor constraintEqualToAnchor:card.topAnchor constant:20],
        [inside.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20],
        [self.keyField.heightAnchor constraintEqualToConstant:48],
        [self.loginButton.heightAnchor constraintEqualToConstant:48]
    ]];
}

- (void)login
{
    NSString *key = [self.keyField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!key.length) {
        self.message.text = @"Digite uma KEY válida.";
        return;
    }
    self.loginButton.enabled = NO;
    self.message.text = @"Validando acesso…";
    NSString *deviceId = AllanV2DeviceID();
    NSURL *url = [NSURL URLWithString:[AllanV2BaseURL stringByAppendingString:@"/api/v2/client/login"]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"key": key, @"deviceId": deviceId, @"deviceModel": UIDevice.currentDevice.model } options:0 error:nil];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            AllanV2LoginController *self = weakSelf;
            if (!self) return;
            self.loginButton.enabled = YES;
            if (error) {
                self.message.text = @"Não foi possível conectar ao servidor.";
                return;
            }
            NSDictionary *json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            if (![json isKindOfClass:NSDictionary.class] || status < 200 || status >= 300 || ![json[@"valid"] boolValue]) {
                NSString *serverError = [json isKindOfClass:NSDictionary.class] && [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : @"";
                self.message.text = serverError.length ? serverError : @"KEY recusada.";
                return;
            }
            UIWindow *window = self.view.window;
            if (!window || !self.protectedRoot) {
                self.message.text = @"Interface principal indisponível.";
                return;
            }
            window.rootViewController = self.protectedRoot;
            [window makeKeyAndVisible];
        });
    }];
    [task resume];
}

@end

UIViewController *AllanV2MakeGate(UIViewController *protectedRoot)
{
    AllanV2LoginController *login = [AllanV2LoginController new];
    login.protectedRoot = protectedRoot;
    return [[UINavigationController alloc] initWithRootViewController:login];
}
