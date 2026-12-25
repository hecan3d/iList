#import "NowPlayingViewController.h"
#import "Theme.h"
#import "Artwork.h"
#import "Player.h"
#import "InnerTube.h"
#import "QueueViewController.h"
#import "LyricsViewController.h"
#import "Localization.h"

@interface UISlider (ILTracking)
- (BOOL)beginTracking:(NSSet<UITouch *> *)touch withEvent:(UIEvent *)event;
- (BOOL)continueTracking:(NSSet<UITouch *> *)touch withEvent:(UIEvent *)event;
@end

// Слайдер, который прыгает точно в точку касания (а не тащит ползунок от старого места)
@interface ILSlider : UISlider
@end
@implementation ILSlider
- (void)setValueFromTouches:(NSSet<UITouch *> *)touches {
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInView:self];
    CGRect tr = [self trackRectForBounds:self.bounds];
    if (tr.size.width <= 1) return;
    CGFloat frac = (p.x - tr.origin.x) / tr.size.width;
    if (frac < 0) frac = 0;
    if (frac > 1) frac = 1;
    float v = self.minimumValue + (float)frac * (self.maximumValue - self.minimumValue);
    [self setValue:v animated:NO];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (BOOL)beginTracking:(NSSet<UITouch *> *)touch withEvent:(UIEvent *)event {
    BOOL r = [super beginTracking:touch withEvent:event];
    [self setValueFromTouches:touch];
    return r;
}
- (BOOL)continueTracking:(NSSet<UITouch *> *)touch withEvent:(UIEvent *)event {
    [super continueTracking:touch withEvent:event];
    [self setValueFromTouches:touch];
    return YES;
}
@end

@interface NowPlayingViewController ()
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *heartButton;
@property (nonatomic, strong) UILabel *topTitle;
@property (nonatomic, strong) UIImageView *artworkView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *leftTime;
@property (nonatomic, strong) UILabel *rightTime;
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UIButton *timerButton;
@property (nonatomic, strong) UIButton *lyricsButton;
@property (nonatomic, strong) UIButton *queueButton;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) NSString *artworkVideoId;
@property (nonatomic, assign) BOOL isScrubbing;
@end

@implementation NowPlayingViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ILTheme background];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.tintColor = [ILTheme textColor];
    [self.closeButton setImage:[ILTheme icon:@"chevronDown" size:22] forState:UIControlStateNormal];
    [self.closeButton addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.closeButton];

    self.heartButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.heartButton.tintColor = [ILTheme secondaryText];
    [self.heartButton setImage:[ILTheme icon:@"heart" size:24] forState:UIControlStateNormal];
    [self.heartButton addTarget:self action:@selector(onLike) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.heartButton];

    self.topTitle = [[UILabel alloc] init];
    self.topTitle.text = ILTR(@"Сейчас играет");
    self.topTitle.font = [ILTheme semiboldFont:13];
    self.topTitle.textColor = [ILTheme secondaryText];
    self.topTitle.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.topTitle];

    self.artworkView = [[UIImageView alloc] init];
    self.artworkView.contentMode = UIViewContentModeScaleAspectFill;
    self.artworkView.clipsToBounds = YES;
    self.artworkView.layer.cornerRadius = 12;
    self.artworkView.backgroundColor = [ILTheme placeholderBackgroundColor];
    [self.view addSubview:self.artworkView];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [ILTheme boldFont:22];
    self.titleLabel.textColor = [ILTheme textColor];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 2;
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.view addSubview:self.titleLabel];

    self.artistLabel = [[UILabel alloc] init];
    self.artistLabel.font = [ILTheme regularFont:18];
    self.artistLabel.textColor = [ILTheme secondaryText];
    self.artistLabel.textAlignment = NSTextAlignmentCenter;
    self.artistLabel.numberOfLines = 1;
    self.artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.view addSubview:self.artistLabel];

    self.slider = [[ILSlider alloc] init];
    self.slider.minimumTrackTintColor = [ILTheme accentColor];
    self.slider.maximumTrackTintColor = [ILTheme sliderTrackColor];
    self.slider.minimumValue = 0;
    self.slider.maximumValue = 1;
    self.slider.continuous = YES;
    [self.slider setThumbImage:[self thumbImage] forState:UIControlStateNormal];
    [self.slider addTarget:self action:@selector(onSliderDown) forControlEvents:UIControlEventTouchDown];
    [self.slider addTarget:self action:@selector(onSliderChanged) forControlEvents:UIControlEventValueChanged];
    [self.slider addTarget:self action:@selector(onSliderUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.view addSubview:self.slider];

    self.leftTime = [[UILabel alloc] init];
    self.leftTime.font = [ILTheme regularFont:12];
    self.leftTime.textColor = [ILTheme secondaryText];
    self.leftTime.textAlignment = NSTextAlignmentLeft;
    [self.view addSubview:self.leftTime];

    self.rightTime = [[UILabel alloc] init];
    self.rightTime.font = [ILTheme regularFont:12];
    self.rightTime.textColor = [ILTheme secondaryText];
    self.rightTime.textAlignment = NSTextAlignmentRight;
    [self.view addSubview:self.rightTime];

    self.prevButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.prevButton.tintColor = [ILTheme accentColor];
    [self.prevButton setImage:[ILTheme icon:@"prev" size:32] forState:UIControlStateNormal];
    [self.prevButton addTarget:self action:@selector(onPrev) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.prevButton];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.tintColor = [ILTheme accentColor];
    [self.playButton setImage:[ILTheme icon:@"play" size:60] forState:UIControlStateNormal];
    [self.playButton addTarget:self action:@selector(onPlay) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.playButton];

    self.nextButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.nextButton.tintColor = [ILTheme accentColor];
    [self.nextButton setImage:[ILTheme icon:@"next" size:32] forState:UIControlStateNormal];
    [self.nextButton addTarget:self action:@selector(onNext) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.nextButton];

    self.shuffleButton = [self makeExtraButton:@"shuffle" action:@selector(onShuffle)];
    self.repeatButton = [self makeExtraButton:@"repeat" action:@selector(onRepeat)];
    self.timerButton = [self makeExtraButton:@"timer" action:@selector(onTimer)];
    self.lyricsButton = [self makeExtraButton:@"lyrics" action:@selector(onLyrics)];
    self.queueButton = [self makeExtraButton:@"queue" action:@selector(onQueue)];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(refresh) name:ILPlayerStateChangedNotification object:nil];
    [nc addObserver:self selector:@selector(updateProgress) name:ILPlayerProgressNotification object:nil];
    [nc addObserver:self selector:@selector(refresh) name:ILPlayerErrorNotification object:nil];
    [nc addObserver:self selector:@selector(refreshHeartIcon) name:ILLikesChangedNotification object:nil];
}

- (UIButton *)makeExtraButton:(NSString *)icon action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tintColor = [ILTheme accentColor];
    [b setImage:[ILTheme icon:icon size:24] forState:UIControlStateNormal];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIImage *)thumbImage {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(12, 12) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[ILTheme accentColor] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 12, 12)] fill];
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    CGFloat safeTop = 20.0;
    if (@available(iOS 11.0, *)) safeTop = MAX(self.view.safeAreaInsets.top, 20.0);
    self.closeButton.frame = CGRectMake(8, safeTop, 44, 44);
    self.heartButton.frame = CGRectMake(W - 8 - 44, safeTop, 44, 44);
    self.topTitle.frame = CGRectMake(W / 2.0 - 80, safeTop + 14, 160, 16);

    // нижний ряд доп. кнопок
    CGFloat rowH = 44.0;
    CGFloat rowY = H - 46.0 - rowH;
    CGFloat bw = 46.0, gap = 12.0;
    NSArray<UIButton *> *extra = @[self.shuffleButton, self.repeatButton, self.timerButton, self.lyricsButton, self.queueButton];
    CGFloat totalW = bw * (CGFloat)extra.count + gap * (CGFloat)(extra.count - 1);
    CGFloat startX = (W - totalW) / 2.0;
    for (NSInteger i = 0; i < (NSInteger)extra.count; i++) {
        extra[i].frame = CGRectMake(startX + i * (bw + gap), rowY, bw, rowH);
    }

    CGFloat playSide = 72.0;
    CGFloat controlsY = rowY - 12.0 - playSide;
    self.playButton.frame = CGRectMake((W - playSide) / 2.0, controlsY, playSide, playSide);
    self.prevButton.frame = CGRectMake(self.playButton.frame.origin.x - 28 - 44, controlsY + 14, 44, 44);
    self.nextButton.frame = CGRectMake(CGRectGetMaxX(self.playButton.frame) + 28, controlsY + 14, 44, 44);
    self.spinner.center = self.playButton.center;

    CGFloat sliderY = controlsY - 54.0;
    self.slider.frame = CGRectMake(24, sliderY, W - 48, 31);
    self.leftTime.frame = CGRectMake(26, sliderY + 26, 64, 15);
    self.rightTime.frame = CGRectMake(W - 26 - 64, sliderY + 26, 64, 15);

    CGFloat artistY = sliderY - 8 - 24;
    self.artistLabel.frame = CGRectMake(24, artistY, W - 48, 24);
    CGFloat titleY = artistY - 4 - 56;
    self.titleLabel.frame = CGRectMake(24, titleY, W - 48, 56);

    CGFloat artTop = safeTop + 42;
    CGFloat artLimit = titleY - 12;
    CGFloat avail = artLimit - artTop;
    if (avail < 120) avail = 120;
    CGFloat side = MIN(W - 48, avail);
    self.artworkView.frame = CGRectMake((W - side) / 2.0, artTop + (avail - side) / 2.0, side, side);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
}

#pragma mark - Actions

- (void)onClose { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)refreshHeartIcon {
    ILTrack *t = [ILPlayer shared].currentTrack;
    BOOL liked = t ? [[ILInnerTube shared] isVideoLiked:t.videoId] : NO;
    [self.heartButton setImage:[ILTheme icon:(liked ? @"heartFill" : @"heart") size:24] forState:UIControlStateNormal];
    self.heartButton.tintColor = liked ? [ILTheme accentColor] : [ILTheme secondaryText];
}

- (void)onLike {
    ILTrack *t = [ILPlayer shared].currentTrack;
    if (!t) return;
    if (![[ILInnerTube shared] isLoggedIn]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Войдите в аккаунт")
                                                                  message:ILTR(@"Лайки сохраняются в «Мне нравится» YouTube Music — войдите во вкладке «Аккаунт».")
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Ок") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    BOOL newLiked = ![[ILInnerTube shared] isVideoLiked:t.videoId];
    self.heartButton.enabled = NO;
    __weak NowPlayingViewController *weak = self;
    [[ILInnerTube shared] setLiked:newLiked forVideo:t.videoId completion:^(NSError *error) {
        NowPlayingViewController *s = weak;
        if (!s) return;
        s.heartButton.enabled = YES;
        [s refreshHeartIcon];
        if (error) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Не удалось поставить лайк")
                                                                      message:error.localizedDescription
                                                               preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Ок") style:UIAlertActionStyleDefault handler:nil]];
            [s presentViewController:a animated:YES completion:nil];
        }
    }];
}
- (void)onPlay { [[ILPlayer shared] togglePlayPause]; }
- (void)onPrev { [[ILPlayer shared] previous]; }
- (void)onNext { [[ILPlayer shared] next]; }
- (void)onShuffle { [[ILPlayer shared] toggleShuffle]; }
- (void)onRepeat { [[ILPlayer shared] cycleRepeatMode]; }

- (void)onLyrics {
    ILTrack *t = [[ILPlayer shared] currentTrack];
    if (!t) return;
    LyricsViewController *vc = [[LyricsViewController alloc] initWithTrack:t];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.navigationBar.prefersLargeTitles = NO;
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)onTimer {
    ILPlayer *p = [ILPlayer shared];
    NSTimeInterval remain = p.sleepTimerRemaining;
    NSString *title = nil;
    if (remain > 0.5) {
        NSInteger mins = (NSInteger)ceil(remain / 60.0);
        title = [NSString stringWithFormat:ILTR(@"Таймер сна: осталось ~%ld мин"), (long)mins];
    } else {
        title = ILTR(@"Таймер сна");
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (remain > 0.5) {
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Выключить таймер") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [[ILPlayer shared] setSleepTimerMinutes:0];
        }]];
    }
    for (NSNumber *m in @[@5, @15, @30, @60]) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:ILTR(@"Через %ld мин"), (long)m.integerValue] style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            [[ILPlayer shared] setSleepTimerMinutes:m.integerValue];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)onQueue {
    QueueViewController *q = [QueueViewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:q];
    nav.navigationBar.prefersLargeTitles = NO;
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)onSliderDown { self.isScrubbing = YES; }

- (void)onSliderChanged {
    self.leftTime.text = [ILTheme formatDuration:(NSInteger)self.slider.value];
    self.rightTime.text = [ILTheme formatDuration:(NSInteger)self.slider.maximumValue];
}

- (void)onSliderUp {
    self.isScrubbing = NO;
    [[ILPlayer shared] seekTo:self.slider.value];
    // прогресс обновится по завершении seek (нотификация ILPlayerProgressNotification)
}

#pragma mark - UI updates

- (void)refresh {
    ILPlayer *p = [ILPlayer shared];
    ILTrack *t = p.currentTrack;
    if (!t) return;
    self.titleLabel.text = t.title;
    self.artistLabel.text = p.lastError.length ? p.lastError : t.artist;
    if (![self.artworkVideoId isEqualToString:t.videoId]) {
        self.artworkVideoId = t.videoId;
        self.artworkView.image = [ILArtwork placeholderArtwork];
        NSString *vid = t.videoId;
        __weak NowPlayingViewController *weak = self;
        [ILArtwork imageForURLString:[ILArtwork largeThumbForVideoId:vid] completion:^(UIImage *image) {
            NowPlayingViewController *s = weak;
            if (s && image && [s.artworkVideoId isEqualToString:vid]) s.artworkView.image = image;
        }];
    }
    if (p.isLoading) {
        self.playButton.hidden = YES;
        [self.spinner startAnimating];
    } else {
        self.playButton.hidden = NO;
        [self.spinner stopAnimating];
        [self.playButton setImage:[ILTheme icon:(p.isPlaying ? @"pause" : @"play") size:60] forState:UIControlStateNormal];
    }
    self.shuffleButton.alpha = p.shuffleEnabled ? 1.0 : 0.35;
    NSInteger rm = p.repeatMode;
    [self.repeatButton setImage:[ILTheme icon:(rm == 2 ? @"repeatOne" : @"repeat") size:24] forState:UIControlStateNormal];
    self.repeatButton.alpha = rm != 0 ? 1.0 : 0.35;
    self.timerButton.alpha = p.sleepTimerRemaining > 0.5 ? 1.0 : 0.35;
    [self refreshHeartIcon];
    [self updateProgress];
}

- (void)updateProgress {
    if (self.isScrubbing) return;
    ILPlayer *p = [ILPlayer shared];
    ILTrack *t = p.currentTrack;
    if (!t) return;
    NSTimeInterval d = [p duration];
    if (d <= 0) d = t.duration;
    if (d > 0 && fabs(self.slider.maximumValue - d) > 0.4) {
        self.slider.maximumValue = d;
    }
    NSTimeInterval cur = [p currentTime];
    if (cur > self.slider.maximumValue) cur = self.slider.maximumValue;
    if (cur < 0) cur = 0;
    self.slider.value = cur;
    self.leftTime.text = [ILTheme formatDuration:(NSInteger)cur];
    self.rightTime.text = [ILTheme formatDuration:(NSInteger)self.slider.maximumValue];
}

@end
