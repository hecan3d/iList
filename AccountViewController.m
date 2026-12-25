#import "AccountViewController.h"
#import "Theme.h"
#import "Artwork.h"
#import "InnerTube.h"
#import "LoginWebViewController.h"
#import "Localization.h"
#import "Scrobble.h"
#import "TrackMenu.h"
#import <WebKit/WebKit.h>

@interface LastFmAuthViewController : UIViewController
- (instancetype)initWithToken:(NSString *)token completion:(void (^)(NSString *username))completion;
@end

@implementation LastFmAuthViewController {
    NSString *_token;
    void (^_completion)(NSString *);
    WKWebView *_webView;
    NSTimer *_timer;
    UIActivityIndicatorView *_spinner;
    BOOL _done;
}
- (instancetype)initWithToken:(NSString *)token completion:(void (^)(NSString *))completion {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _token = [token copy];
        _completion = [completion copy];
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ILTheme background];
    self.title = @"Last.fm";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:ILTR(@"Отмена") style:UIBarButtonItemStylePlain target:self action:@selector(onCancel)];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _spinner.hidesWhenStopped = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_spinner];
    _webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:[WKWebViewConfiguration new]];
    [self.view addSubview:_webView];
    NSURL *url = [NSURL URLWithString:[ILScrobble lastFmAuthURLForToken:_token]];
    if (url) [_webView loadRequest:[NSURLRequest requestWithURL:url]];
    _timer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(poll) userInfo:nil repeats:YES];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _webView.frame = self.view.bounds;
}
- (void)dealloc {
    [_timer invalidate];
}
- (void)onCancel {
    [_timer invalidate];
    _timer = nil;
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}
- (void)poll {
    if (_done) return;
    __weak LastFmAuthViewController *weak = self;
    [ILScrobble lastFmFetchSessionForToken:_token completion:^(NSString *username, NSError *error) {
        LastFmAuthViewController *s = weak;
        if (!s || s->_done) return;
        if (username.length > 0) {
            s->_done = YES;
            [s->_timer invalidate];
            s->_timer = nil;
            void (^cb)(NSString *) = s->_completion;
            [s.navigationController dismissViewControllerAnimated:YES completion:^{ if (cb) cb(username); }];
        }
    }];
}
@end

@interface ILAccountCell : UITableViewCell
@property (nonatomic, strong) UIImageView *avatarView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *emailLabel;
@property (nonatomic, copy) NSString *currentURL;
- (void)configureWithName:(NSString *)name email:(NSString *)email thumb:(NSString *)thumb;
@end

@implementation ILAccountCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _avatarView = [[UIImageView alloc] init];
        _avatarView.contentMode = UIViewContentModeScaleAspectFill;
        _avatarView.clipsToBounds = YES;
        _avatarView.layer.cornerRadius = 28;
        _avatarView.backgroundColor = [ILTheme placeholderBackgroundColor];
        [self.contentView addSubview:_avatarView];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [ILTheme boldFont:18];
        _nameLabel.textColor = [ILTheme textColor];
        [self.contentView addSubview:_nameLabel];
        _emailLabel = [[UILabel alloc] init];
        _emailLabel.font = [ILTheme regularFont:14];
        _emailLabel.textColor = [ILTheme secondaryText];
        [self.contentView addSubview:_emailLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _avatarView.frame = CGRectMake(16, (h - 56) / 2.0, 56, 56);
    CGFloat x = 16 + 56 + 14;
    _nameLabel.frame = CGRectMake(x, h / 2.0 - 23, w - x - 16, 22);
    _emailLabel.frame = CGRectMake(x, h / 2.0 + 1, w - x - 16, 18);
}

- (void)configureWithName:(NSString *)name email:(NSString *)email thumb:(NSString *)thumb {
    self.nameLabel.text = name;
    self.emailLabel.text = email;
    self.avatarView.image = nil;
    self.currentURL = thumb ?: @"";
    if (self.currentURL.length == 0) return;
    NSString *key = self.currentURL;
    __weak ILAccountCell *weak = self;
    [ILArtwork imageForURLString:key completion:^(UIImage *image) {
        if (image && [weak.currentURL isEqualToString:key]) weak.avatarView.image = image;
    }];
}

@end

@interface AccountViewController ()
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *headerTitle;
@property (nonatomic, strong) UILabel *headerSubtitle;
@property (nonatomic, assign) BOOL fetching;
@property (nonatomic, assign) CGFloat lastHeaderWidth;
@property (nonatomic, assign) BOOL lastHeaderLogged;
@end

@implementation AccountViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Аккаунт");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.tableView.backgroundColor = [ILTheme groupedBackground];
    self.tableView.separatorColor = [ILTheme separatorColor];
    [self.tableView registerClass:[ILAccountCell class] forCellReuseIdentifier:@"AccountCell"];
    [self buildHeader];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAuthChanged) name:ILAuthChangedNotification object:nil];
    [self refreshHeader];
    if ([[ILInnerTube shared] isLoggedIn] && [ILInnerTube shared].accountName.length == 0 && !self.fetching) {
        self.fetching = YES;
        [[ILInnerTube shared] fetchAccountInfoWithCompletion:^(ILAccountInfo *info, NSError *error) {
            self.fetching = NO;
            if (info) {
                [ILInnerTube shared].accountName = info.name ?: @"";
                [ILInnerTube shared].accountEmail = info.email ?: @"";
                [ILInnerTube shared].accountThumb = info.thumbnailURLString ?: @"";
                [self.tableView reloadData];
            }
        }];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onAuthChanged {
    [self refreshHeader];
    [self.tableView reloadData];
}

- (void)buildHeader {
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 140)];
    self.headerTitle = [[UILabel alloc] init];
    self.headerTitle.font = [ILTheme boldFont:20];
    self.headerTitle.textColor = [ILTheme textColor];
    self.headerTitle.textAlignment = NSTextAlignmentCenter;
    self.headerTitle.numberOfLines = 0;
    [self.headerView addSubview:self.headerTitle];
    self.headerSubtitle = [[UILabel alloc] init];
    self.headerSubtitle.font = [ILTheme regularFont:14];
    self.headerSubtitle.textColor = [ILTheme secondaryText];
    self.headerSubtitle.textAlignment = NSTextAlignmentCenter;
    self.headerSubtitle.numberOfLines = 0;
    [self.headerView addSubview:self.headerSubtitle];
}

- (void)refreshHeader {
    BOOL logged = [[ILInnerTube shared] isLoggedIn];
    if (logged) {
        self.headerTitle.text = ILTR(@"Вы вошли в аккаунт");
        self.headerSubtitle.text = ILTR(@"Плейлисты и «Мне нравится» доступны во вкладке «Медиатека».");
    } else {
        self.headerTitle.text = ILTR(@"Войдите в аккаунт Google");
        self.headerSubtitle.text = ILTR(@"Чтобы видеть свои плейлисты и отметки «Нравится» из YouTube Music.");
    }
    [self layoutHeader];
}

- (void)layoutHeader {
    CGFloat w = self.view.bounds.size.width;
    if (w < 10) w = 320;
    BOOL logged = [[ILInnerTube shared] isLoggedIn];
    self.headerView.frame = CGRectMake(0, 0, w, 136);
    self.headerTitle.frame = CGRectMake(24, 30, w - 48, 28);
    CGSize sub = [self.headerSubtitle.text boundingRectWithSize:CGSizeMake(w - 64, 80) options:NSStringDrawingUsesLineFragmentOrigin
                                                    attributes:@{NSFontAttributeName: self.headerSubtitle.font} context:nil].size;
    self.headerSubtitle.frame = CGRectMake(32, 62, w - 64, ceil(sub.height) + 4);
    if (fabs(self.lastHeaderWidth - w) > 0.5 || self.lastHeaderLogged != logged) {
        self.lastHeaderWidth = w;
        self.lastHeaderLogged = logged;
        UIView *wanted = logged ? nil : self.headerView;
        if (self.tableView.tableHeaderView != wanted) {
            self.tableView.tableHeaderView = wanted;
        }
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutHeader];
}

#pragma mark - Login

- (void)startLogin {
    LoginWebViewController *login = [LoginWebViewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:login];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)confirmLogout {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Выйти из аккаунта?") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Выйти") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        [[ILInnerTube shared] logout];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)onLanguage {
    ILLanguage cur = ILLanguageCurrentSetting();
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Язык интерфейса") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSNumber *> *opts = @[@(ILLanguageSystem), @(ILLanguageRussian), @(ILLanguageEnglish)];
    NSArray<NSString *> *titles = @[
        [NSString stringWithFormat:@"%@ (%@)", ILTR(@"Системный"), ILSystemLanguageDisplay()],
        @"Русский",
        @"English"
    ];
    for (NSInteger i = 0; i < (NSInteger)opts.count; i++) {
        BOOL selected = (opts[i].integerValue == (NSInteger)cur);
        NSString *t = [NSString stringWithFormat:@"%@%@", selected ? @"✓ " : @"", titles[i]];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            ILSetLanguageSetting((ILLanguage)opts[i].integerValue);
            [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [[ILInnerTube shared] isLoggedIn] ? 4 : 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 1) return 3;
    if (section == 2) return 2;
    return 1;
}

- (void)onListenBrainz {
    NSString *existing = [ILScrobble listenBrainzToken];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Токен ListenBrainz")
                                                              message:ILTR(@"Вставьте токен из настроек ListenBrainz (listenbrainz.org/settings)")
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = existing ?: @"";
        tf.placeholder = @"Token";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak AccountViewController *weak = self;
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Сохранить") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        NSString *token = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [ILScrobble setListenBrainzToken:token ?: @""];
        [weak.tableView reloadData];
        ILShowToast(weak.view, token.length ? ILTR(@"ListenBrainz подключён") : ILTR(@"ListenBrainz отключён"));
    }]];
    if (existing.length > 0) {
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отключить") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [ILScrobble setListenBrainzToken:@""];
            [weak.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)onLastFm {
    NSString *user = [ILScrobble lastFmUsername];
    __weak AccountViewController *weak = self;
    if (user.length > 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Отключить Last.fm?") message:user preferredStyle:UIAlertControllerStyleActionSheet];
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отключить") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [ILScrobble setLastFmSessionKey:@"" username:@""];
            [weak.tableView reloadData];
        }]];
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    [ILScrobble lastFmRequestTokenWithCompletion:^(NSString *token, NSError *error) {
        AccountViewController *s = weak;
        if (!s) return;
        if (error || token.length == 0) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Не удалось войти в Last.fm") message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Ок") style:UIAlertActionStyleDefault handler:nil]];
            [s presentViewController:a animated:YES completion:nil];
            return;
        }
        LastFmAuthViewController *vc = [[LastFmAuthViewController alloc] initWithToken:token completion:^(NSString *username) {
            AccountViewController *s2 = weak;
            if (!s2) return;
            [s2.tableView reloadData];
            ILShowToast(s2.view, [NSString stringWithFormat:ILTR(@"Last.fm подключён: %@"), username ?: @""]);
        }];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [s presentViewController:nav animated:YES completion:nil];
    }];
}

- (void)onDarkSwitch:(UISwitch *)sw {
    [ILTheme setDarkMode:sw.isOn];
}

- (void)onAccent {
    NSArray<NSString *> *names = [ILTheme accentNames];
    NSInteger cur = [ILTheme accentIndex];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Акцентный цвет") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        NSString *t = [NSString stringWithFormat:@"%@%@", i == cur ? @"✓ " : @"", names[i]];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            [ILTheme setAccentIndex:i];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([[ILInnerTube shared] isLoggedIn] && indexPath.section == 0) return 84;
    return 50;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 1) return ILTR(@"Настройки");
    if (section == 2) return ILTR(@"Скробблинг");
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    BOOL logged = [[ILInnerTube shared] isLoggedIn];
    NSInteger last = logged ? 3 : 2;
    if (section == last) {
        return ILTR(@"iList 0.1.0 — лёгкий клиент YouTube Music для iOS 12.");
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILInnerTube *it = [ILInnerTube shared];
    if (indexPath.section == 1) {
        static NSString *sid = @"SettingsCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:sid];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:sid];
        cell.backgroundColor = [ILTheme cellBackground];
        cell.imageView.image = nil;
        cell.accessoryView = nil;
        cell.textLabel.font = [ILTheme regularFont:17];
        cell.textLabel.textColor = [ILTheme textColor];
        cell.detailTextLabel.font = [ILTheme regularFont:15];
        cell.detailTextLabel.textColor = [ILTheme secondaryText];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        if (indexPath.row == 0) {
            cell.textLabel.text = ILTR(@"Язык интерфейса");
            cell.detailTextLabel.text = ILCurrentLanguageDisplay();
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = ILTR(@"Тёмная тема");
            cell.detailTextLabel.text = @"";
            cell.accessoryType = UITableViewCellAccessoryNone;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *sw = [[UISwitch alloc] init];
            sw.onTintColor = [ILTheme accentColor];
            sw.on = [ILTheme darkMode];
            [sw addTarget:self action:@selector(onDarkSwitch:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        } else {
            NSArray<NSString *> *names = [ILTheme accentNames];
            NSInteger idx = [ILTheme accentIndex];
            cell.textLabel.text = ILTR(@"Акцентный цвет");
            cell.detailTextLabel.text = idx >= 0 && idx < (NSInteger)names.count ? names[idx] : @"";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
            UIImage *dot = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(22, 22) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [[ILTheme accentColor] setFill];
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(2, 2, 18, 18)] fill];
            }];
            cell.imageView.image = dot;
        }
        return cell;
    }
    if (indexPath.section == 2) {
        static NSString *sid = @"SettingsCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:sid];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:sid];
        cell.backgroundColor = [ILTheme cellBackground];
        cell.imageView.image = nil;
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.font = [ILTheme regularFont:17];
        cell.textLabel.textColor = [ILTheme textColor];
        cell.detailTextLabel.font = [ILTheme regularFont:15];
        cell.detailTextLabel.textColor = [ILTheme secondaryText];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"ListenBrainz";
            cell.detailTextLabel.text = [ILScrobble listenBrainzToken].length ? ILTR(@"Подключён") : ILTR(@"Не подключён");
        } else {
            cell.textLabel.text = @"Last.fm";
            NSString *u = [ILScrobble lastFmUsername];
            cell.detailTextLabel.text = u.length ? u : ILTR(@"Не подключён");
        }
        return cell;
    }
    if (indexPath.section == 0 && it.isLoggedIn) {
        ILAccountCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AccountCell" forIndexPath:indexPath];
        [cell configureWithName:it.accountName email:it.accountEmail thumb:it.accountThumb];
        return cell;
    }
    static NSString *cid = @"ActionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    cell.backgroundColor = [ILTheme cellBackground];
    cell.textLabel.textAlignment = NSTextAlignmentLeft;
    cell.textLabel.font = [ILTheme regularFont:17];
    cell.textLabel.textColor = [ILTheme accentColor];
    if (it.isLoggedIn) {
        cell.textLabel.text = ILTR(@"Выйти из аккаунта");
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    } else {
        cell.textLabel.text = ILTR(@"Войти в аккаунт Google");
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        if (indexPath.row == 0) [self onLanguage];
        else if (indexPath.row == 2) [self onAccent];
        return;
    }
    if (indexPath.section == 2) {
        if (indexPath.row == 0) [self onListenBrainz];
        else [self onLastFm];
        return;
    }
    if ([[ILInnerTube shared] isLoggedIn]) {
        if (indexPath.section == 3) [self confirmLogout];
    } else if (indexPath.section == 0) {
        [self startLogin];
    }
}

@end
