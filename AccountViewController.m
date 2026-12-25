#import "AccountViewController.h"
#import "Theme.h"
#import "Artwork.h"
#import "InnerTube.h"
#import "LoginWebViewController.h"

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
        _avatarView.backgroundColor = [UIColor colorWithWhite:0.88 alpha:1];
        [self.contentView addSubview:_avatarView];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [ILTheme boldFont:18];
        _nameLabel.textColor = [UIColor blackColor];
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
    self.title = @"Аккаунт";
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
    self.headerTitle.textColor = [UIColor blackColor];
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
        self.headerTitle.text = @"Вы вошли в аккаунт";
        self.headerSubtitle.text = @"Плейлисты и «Мне нравится» доступны во вкладке «Медиатека».";
    } else {
        self.headerTitle.text = @"Войдите в аккаунт Google";
        self.headerSubtitle.text = @"Чтобы видеть свои плейлисты и отметки «Нравится» из YouTube Music.";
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
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Выйти из аккаунта?" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Выйти" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        [[ILInnerTube shared] logout];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [[ILInnerTube shared] isLoggedIn] ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([[ILInnerTube shared] isLoggedIn] && indexPath.section == 0) return 84;
    return 50;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    BOOL logged = [[ILInnerTube shared] isLoggedIn];
    if ((logged && section == 1) || (!logged && section == 0)) {
        return @"iList 0.1.0 — лёгкий клиент YouTube Music для iOS 12.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILInnerTube *it = [ILInnerTube shared];
    if (it.isLoggedIn && indexPath.section == 0) {
        ILAccountCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AccountCell" forIndexPath:indexPath];
        [cell configureWithName:it.accountName email:it.accountEmail thumb:it.accountThumb];
        return cell;
    }
    static NSString *cid = @"ActionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    cell.textLabel.textAlignment = NSTextAlignmentLeft;
    cell.textLabel.font = [ILTheme regularFont:17];
    cell.textLabel.textColor = [ILTheme accentColor];
    if (it.isLoggedIn) {
        cell.textLabel.text = @"Выйти из аккаунта";
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    } else {
        cell.textLabel.text = @"Войти в аккаунт Google";
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([[ILInnerTube shared] isLoggedIn]) {
        if (indexPath.section == 1) [self confirmLogout];
    } else {
        [self startLogin];
    }
}

@end
