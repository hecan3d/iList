#import "LoginWebViewController.h"
#import <WebKit/WebKit.h>
#import "Theme.h"
#import "InnerTube.h"
#import "Log.h"
#import "Localization.h"

@interface LoginWebViewController () <WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, assign) BOOL extracting;
@property (nonatomic, strong) UIView *hud;
@property (nonatomic, strong) UILabel *hudLabel;
@property (nonatomic, copy) NSString *lastExtractInfo;
@property (nonatomic, assign) NSInteger validationAttempts;
@end

@implementation LoginWebViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ILTheme background];
    self.title = ILTR(@"Вход в аккаунт");
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(onCancel)];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.applicationNameForUserAgent = [NSString stringWithFormat:@"Version/%@ Safari/604.1", [UIDevice currentDevice].systemVersion];
    self.webView = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:cfg];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.navigationDelegate = self;
    self.webView.allowsBackForwardNavigationGestures = YES;
    [self.view addSubview:self.webView];

    // HUD во время извлечения данных входа
    self.hud = [[UIView alloc] initWithFrame:self.view.bounds];
    self.hud.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.hud.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    self.hud.hidden = YES;
    UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    sp.tag = 777;
    [sp startAnimating];
    sp.center = CGPointMake(self.view.bounds.size.width / 2.0, self.view.bounds.size.height / 2.0 - 20);
    sp.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.hud addSubview:sp];
    self.hudLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, self.view.bounds.size.height / 2.0 + 8, self.view.bounds.size.width - 40, 44)];
    self.hudLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    self.hudLabel.text = ILTR(@"Входим в аккаунт…");
    self.hudLabel.font = [ILTheme regularFont:16];
    self.hudLabel.textColor = [ILTheme secondaryText];
    self.hudLabel.textAlignment = NSTextAlignmentCenter;
    self.hudLabel.numberOfLines = 2;
    [self.hud addSubview:self.hudLabel];
    [self.view addSubview:self.hud];

    ILLog(@"login: viewDidLoad, loading accounts.google.com");
    [self clearCookiesAndLoad];
}

- (void)showHud:(NSString *)text {
    self.hudLabel.text = text;
    self.hud.hidden = NO;
    [(UIActivityIndicatorView *)[self.hud viewWithTag:777] startAnimating];
    [self.view bringSubviewToFront:self.hud];
}

- (void)clearCookiesAndLoad {
    WKWebsiteDataStore *store = self.webView.configuration.websiteDataStore;
    WKHTTPCookieStore *cookieStore = store.httpCookieStore;
    [cookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        ILLog(@"login: clearing %lu cookies", (unsigned long)cookies.count);
        if (cookies.count == 0) {
            [self loadLoginPage];
            return;
        }
        __block NSInteger remaining = (NSInteger)cookies.count;
        for (NSHTTPCookie *c in cookies) {
            [cookieStore deleteCookie:c completionHandler:^{
                remaining--;
                if (remaining <= 0) dispatch_async(dispatch_get_main_queue(), ^{ [self loadLoginPage]; });
            }];
        }
    }];
}

- (void)loadLoginPage {
    NSURL *url = [NSURL URLWithString:@"https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com"];
    [self.webView loadRequest:[NSURLRequest requestWithURL:url]];
}

- (void)onCancel {
    ILLog(@"login: cancelled by user");
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *u = navigationAction.request.URL;
    if (u.host.length) ILLog(@"login: nav %@%@", u.host, u.path.length > 80 ? [u.path substringToIndex:80] : (u.path ?: @""));
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    [self.spinner startAnimating];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self.spinner stopAnimating];
    NSURL *url = webView.URL;
    ILLog(@"login: didFinish %@%@", url.host, url.path);
    if ([url.scheme isEqualToString:@"https"] && [url.host isEqualToString:@"music.youtube.com"] && !self.extracting) {
        [webView evaluateJavaScript:@"document.title" completionHandler:^(id result, NSError *error) {
            ILLog(@"login: page title=%@ err=%@", result, error.localizedDescription);
        }];
        [self tryExtractAuth];
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self.spinner stopAnimating];
    if (error.code == NSURLErrorCancelled) return;
    ILLog(@"login: didFailProvisional %@ %@", @(error.code), error.localizedDescription);
    [self showLoadError:error];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self.spinner stopAnimating];
    if (error.code == NSURLErrorCancelled) return;
    ILLog(@"login: didFail %@ %@", @(error.code), error.localizedDescription);
    [self showLoadError:error];
}

- (void)showLoadError:(NSError *)error {
    if (self.presentedViewController) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Не удалось загрузить страницу")
                                                              message:error.localizedDescription ?: ILTR(@"Проверьте подключение к интернету.")
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Повторить") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) { [self loadLoginPage]; }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Auth extraction

- (void)tryExtractAuth {
    self.extracting = YES;
    self.validationAttempts = 0;
    [self.spinner startAnimating];
    self.webView.userInteractionEnabled = NO;
    [self showHud:ILTR(@"Входим в аккаунт…")];
    ILLog(@"login: tryExtractAuth start");
    [self attemptExtractWithRetries:100];
}

- (void)attemptExtractWithRetries:(NSInteger)left {
    // ES5-only JS: iOS 12 WebKit has no globalThis / optional chaining
    NSString *js = @"(function(){try{var c=(typeof ytcfg!=='undefined'&&ytcfg&&ytcfg.get)?ytcfg:(window.ytcfg||null);var y=window.yt||null;var vd=(c&&c.get&&c.get('VISITOR_DATA'))||(y&&y.config_&&y.config_.VISITOR_DATA)||'';var ds=(c&&c.get&&c.get('DATASYNC_ID'))||(y&&y.config_&&y.config_.DATASYNC_ID)||'';var si=(c&&c.get)?c.get('SESSION_INDEX'):undefined;if(si===undefined||si===null)si=(y&&y.config_&&y.config_.SESSION_INDEX);if(si===undefined||si===null)si='';return JSON.stringify({visitorData:vd||'',dataSyncId:ds||'',authUser:String(si),hasYtcfg:!!c,hasYt:!!y});}catch(e){return JSON.stringify({error:String(e)});}})()";
    __weak LoginWebViewController *weak = self;
    [self.webView evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        LoginWebViewController *s = weak;
        if (!s) return;
        if (error) ILLog(@"login: js error %@", error.localizedDescription);
        NSString *cfgStr = [result isKindOfClass:[NSString class]] ? result : nil;
        NSDictionary *cfg = nil;
        if (cfgStr.length) {
            id parsed = [NSJSONSerialization JSONObjectWithData:[cfgStr dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
            if ([parsed isKindOfClass:[NSDictionary class]]) cfg = parsed;
        }
        WKHTTPCookieStore *cookieStore = s.webView.configuration.websiteDataStore.httpCookieStore;
        [cookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
            dispatch_async(dispatch_get_main_queue(), ^{
                LoginWebViewController *s2 = weak;
                if (s2) [s2 handleExtractAttempt:left cfg:cfg cookies:cookies];
            });
        }];
    }];
}

- (void)handleExtractAttempt:(NSInteger)left cfg:(NSDictionary *)cfg cookies:(NSArray<NSHTTPCookie *> *)cookies {
    NSMutableArray *ytCookies = [NSMutableArray array];
    for (NSHTTPCookie *c in cookies) {
        NSString *d = [c.domain hasPrefix:@"."] ? [c.domain substringFromIndex:1] : c.domain;
        if ([d isEqualToString:@"youtube.com"] || [d hasSuffix:@".youtube.com"]) [ytCookies addObject:c];
    }
    NSDictionary *fields = [NSHTTPCookie requestHeaderFieldsWithCookies:ytCookies];
    NSString *cookieHeader = fields[@"Cookie"] ?: @"";
    NSString *visitor = [cfg[@"visitorData"] isKindOfClass:[NSString class]] ? cfg[@"visitorData"] : @"";
    NSString *dataSyncId = [cfg[@"dataSyncId"] isKindOfClass:[NSString class]] ? cfg[@"dataSyncId"] : @"";
    NSString *authUser = [cfg[@"authUser"] isKindOfClass:[NSString class]] ? cfg[@"authUser"] : @"0";
    BOOL cookieOk = [cookieHeader containsString:@"SAPISID="] || [cookieHeader containsString:@"__Secure-3PAPISID="] || [cookieHeader containsString:@"__Secure-1PAPISID="];
    NSString *info = [NSString stringWithFormat:@"left=%ld visitor=%lu cookieLen=%lu ytCookies=%lu sapisid=%d cfg=%@",
                      (long)left, (unsigned long)visitor.length, (unsigned long)cookieHeader.length,
                      (unsigned long)ytCookies.count, cookieOk, cfg ? @"yes" : @"nil"];
    self.lastExtractInfo = info;
    static NSString *lastLogged;
    if (![lastLogged isEqualToString:info] || (left % 10 == 0)) {
        ILLog(@"login: extract %@", info);
        lastLogged = info;
    }
    if (visitor.length > 10 && cookieHeader.length > 0 && cookieOk) {
        self.hudLabel.text = ILTR(@"Проверяем аккаунт…");
        self.validationAttempts++;
        __weak LoginWebViewController *weak = self;
        [[ILInnerTube shared] loginWithCookie:cookieHeader visitorData:visitor dataSyncId:dataSyncId authUser:authUser completion:^(ILAccountInfo *acct, NSError *error) {
            LoginWebViewController *s = weak;
            if (!s) return;
            if (acct && acct.name.length) {
                ILLog(@"login: SUCCESS name=%@ email=%@", acct.name, acct.email);
                s.extracting = NO;
                [s.spinner stopAnimating];
                s.hud.hidden = YES;
                s.webView.userInteractionEnabled = YES;
                void (^done)(void) = s.onFinished;
                UIViewController *presenter = s.navigationController ?: s;
                [presenter dismissViewControllerAnimated:YES completion:^{ if (done) done(); }];
            } else {
                ILLog(@"login: validation failed (%ld) %@", (long)s.validationAttempts, error.localizedDescription);
                s.lastExtractInfo = [NSString stringWithFormat:ILTR(@"проверка аккаунта: %@"), error.localizedDescription ?: ILTR(@"ошибка")];
                if (s.validationAttempts < 2) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        if (s.extracting) [s handleExtractAttempt:left cfg:cfg cookies:cookies];
                    });
                } else {
                    [s finishExtractFailed];
                }
            }
        }];
        return;
    }
    if (left <= 0) { [self finishExtractFailed]; return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (self.extracting) [self attemptExtractWithRetries:left - 1];
    });
}

- (void)finishExtractFailed {
    self.extracting = NO;
    [self.spinner stopAnimating];
    self.hud.hidden = YES;
    self.webView.userInteractionEnabled = YES;
    ILLog(@"login: FAILED %@", self.lastExtractInfo);
    NSString *detail = self.lastExtractInfo.length ? [NSString stringWithFormat:@"\n\n%@", self.lastExtractInfo] : @"";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Не удалось войти")
                                                              message:[ILTR(@"Не получилось получить данные авторизации. Попробуйте войти ещё раз.") stringByAppendingString:detail]
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Повторить") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) { [self tryExtractAuth]; }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
