#import <UIKit/UIKit.h>
#import "Theme.h"
#import "Player.h"
#import "MiniPlayerView.h"
#import "InnerTube.h"
#import "HomeViewController.h"
#import "SearchViewController.h"
#import "LibraryViewController.h"
#import "AccountViewController.h"
#import "NowPlayingViewController.h"
#import "Localization.h"

@interface ILTabBarController : UITabBarController
@property (nonatomic, strong) ILMiniPlayerView *miniPlayer;
@end

@implementation ILTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ILTheme background];

    HomeViewController *home = [[HomeViewController alloc] initWithStyle:UITableViewStylePlain];
    SearchViewController *search = [[SearchViewController alloc] initWithStyle:UITableViewStylePlain];
    LibraryViewController *library = [[LibraryViewController alloc] initWithStyle:UITableViewStyleGrouped];
    AccountViewController *account = [[AccountViewController alloc] initWithStyle:UITableViewStyleGrouped];

    UINavigationController *n0 = [[UINavigationController alloc] initWithRootViewController:home];
    UINavigationController *n1 = [[UINavigationController alloc] initWithRootViewController:search];
    UINavigationController *n2 = [[UINavigationController alloc] initWithRootViewController:library];
    UINavigationController *n3 = [[UINavigationController alloc] initWithRootViewController:account];
    for (UINavigationController *n in @[n0, n1, n2, n3]) {
        n.navigationBar.prefersLargeTitles = YES;
        n.tabBarItem.imageInsets = UIEdgeInsetsMake(2, 0, -2, 0);
    }
    n0.tabBarItem = [[UITabBarItem alloc] initWithTitle:ILTR(@"Главная") image:[ILTheme icon:@"home" size:26] selectedImage:[ILTheme icon:@"homeFill" size:26]];
    n1.tabBarItem = [[UITabBarItem alloc] initWithTitle:ILTR(@"Поиск") image:[ILTheme icon:@"search" size:26] selectedImage:[ILTheme icon:@"searchFill" size:26]];
    n2.tabBarItem = [[UITabBarItem alloc] initWithTitle:ILTR(@"Медиатека") image:[ILTheme icon:@"library" size:26] selectedImage:[ILTheme icon:@"libraryFill" size:26]];
    n3.tabBarItem = [[UITabBarItem alloc] initWithTitle:ILTR(@"Аккаунт") image:[ILTheme icon:@"account" size:26] selectedImage:[ILTheme icon:@"accountFill" size:26]];
    self.viewControllers = @[n0, n1, n2, n3];

    self.miniPlayer = [[ILMiniPlayerView alloc] initWithFrame:CGRectZero];
    __weak ILTabBarController *weak = self;
    self.miniPlayer.onTap = ^{
        ILTabBarController *s = weak;
        if (!s) return;
        NowPlayingViewController *np = [NowPlayingViewController new];
        np.modalPresentationStyle = UIModalPresentationFullScreen;
        [s presentViewController:np animated:YES completion:nil];
    };
    [self.view addSubview:self.miniPlayer];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat tabY = self.tabBar.frame.origin.y;
    self.miniPlayer.frame = CGRectMake(0, tabY - ILMiniPlayerHeight, w, ILMiniPlayerHeight);
    [self.miniPlayer refresh];
    [self.miniPlayer setNeedsLayout];
}

@end

#pragma mark - AppDelegate

@interface ILAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation ILAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [ILTheme applyAppearance];

    [[ILPlayer shared] setupAudioSession];
    [[ILPlayer shared] restorePlaybackState];
    if ([[ILInnerTube shared] isLoggedIn]) {
        [[ILInnerTube shared] refreshLikedWithCompletion:^(NSError *e) {}];
    }

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [ILTheme background];
    self.window.rootViewController = [ILTabBarController new];
    [self.window makeKeyAndVisible];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAppearanceChanged) name:ILLanguageChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAppearanceChanged) name:ILThemeChangedNotification object:nil];
    return YES;
}

- (void)onAppearanceChanged {
    [ILTheme applyAppearance];
    UIWindow *w = self.window;
    ILTabBarController *tab = [ILTabBarController new];
    w.rootViewController = tab;
    [UIView transitionWithView:w duration:0.25 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{} completion:nil];
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([ILAppDelegate class]));
    }
}
