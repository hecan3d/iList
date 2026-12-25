#import "MiniPlayerView.h"
#import "Theme.h"
#import "Artwork.h"
#import "Player.h"

const CGFloat ILMiniPlayerHeight = 56.0;

@interface ILMiniPlayerView ()
@property (nonatomic, strong) UIView *hairline;
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) NSString *currentVideoId;
@end

@implementation ILMiniPlayerView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [ILTheme cellBackground];
        self.hidden = YES;
        _hairline = [[UIView alloc] init];
        _hairline.backgroundColor = [ILTheme separatorColor];
        [self addSubview:_hairline];
        _artView = [[UIImageView alloc] init];
        _artView.contentMode = UIViewContentModeScaleAspectFill;
        _artView.clipsToBounds = YES;
        _artView.layer.cornerRadius = 3;
        _artView.backgroundColor = [ILTheme placeholderBackgroundColor];
        [self addSubview:_artView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme semiboldFont:14];
        _titleLabel.textColor = [ILTheme textColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:12];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_subtitleLabel];
        _playButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _playButton.tintColor = [ILTheme accentColor];
        [_playButton addTarget:self action:@selector(onPlay:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_playButton];
        _nextButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _nextButton.tintColor = [ILTheme accentColor];
        [_nextButton setImage:[ILTheme icon:@"next" size:22] forState:UIControlStateNormal];
        [_nextButton addTarget:self action:@selector(onNext:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_nextButton];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _spinner.hidesWhenStopped = YES;
        [self addSubview:_spinner];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTapGesture:)];
        [self addGestureRecognizer:tap];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:ILPlayerStateChangedNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:ILPlayerProgressNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _hairline.frame = CGRectMake(0, 0, w, 0.5);
    _artView.frame = CGRectMake(12, (h - 42) / 2.0, 42, 42);
    CGFloat buttonsW = 40 + 40;
    _nextButton.frame = CGRectMake(w - 6 - 40, (h - 40) / 2.0, 40, 40);
    _playButton.frame = CGRectMake(w - 6 - buttonsW, (h - 40) / 2.0, 40, 40);
    _spinner.center = _playButton.center;
    CGFloat textX = 12 + 42 + 10;
    CGFloat textW = w - textX - buttonsW - 12;
    _titleLabel.frame = CGRectMake(textX, h / 2.0 - 17, textW, 17);
    _subtitleLabel.frame = CGRectMake(textX, h / 2.0 + 1, textW, 15);
}

- (void)refresh {
    ILPlayer *p = [ILPlayer shared];
    ILTrack *t = p.currentTrack;
    if (!t) { self.hidden = YES; return; }
    self.hidden = NO;
    self.titleLabel.text = t.title;
    self.subtitleLabel.text = t.artist;
    if (![self.currentVideoId isEqualToString:t.videoId]) {
        self.currentVideoId = t.videoId;
        self.artView.image = [ILArtwork placeholderArtwork];
        NSString *vid = t.videoId;
        [[ILArtwork class] imageForURLString:[ILArtwork thumbForVideoId:vid] completion:^(UIImage *image) {
            if (image && [self.currentVideoId isEqualToString:vid]) self.artView.image = image;
        }];
    }
    if (p.isLoading) {
        self.playButton.hidden = YES;
        [self.spinner startAnimating];
    } else {
        self.playButton.hidden = NO;
        [self.spinner stopAnimating];
        NSString *icon = p.isPlaying ? @"pause" : @"play";
        [self.playButton setImage:[ILTheme icon:icon size:24] forState:UIControlStateNormal];
    }
}

- (void)onPlay:(UIButton *)b {
    [[ILPlayer shared] togglePlayPause];
}

- (void)onNext:(UIButton *)b {
    [[ILPlayer shared] next];
}

- (void)onTapGesture:(UITapGestureRecognizer *)g {
    CGPoint pt = [g locationInView:self];
    if (CGRectContainsPoint(self.playButton.frame, pt) || CGRectContainsPoint(self.nextButton.frame, pt)) return;
    if (self.onTap) self.onTap();
}

@end
