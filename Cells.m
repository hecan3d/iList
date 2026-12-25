#import "Cells.h"
#import "Theme.h"
#import "Artwork.h"

@interface ILTrackCell ()
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UIButton *moreButton;
@property (nonatomic, copy) void (^onMore)(void);
@property (nonatomic, copy) NSString *currentVideoId;
@property (nonatomic, copy) NSString *currentURLString;
@end

@implementation ILTrackCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _artView = [[UIImageView alloc] init];
        _artView.contentMode = UIViewContentModeScaleAspectFill;
        _artView.clipsToBounds = YES;
        _artView.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
        [self.contentView addSubview:_artView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme titleFont];
        _titleLabel.textColor = [ILTheme textColor];
        _titleLabel.numberOfLines = 1;
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:13];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        _subtitleLabel.numberOfLines = 1;
        [self.contentView addSubview:_subtitleLabel];
        _durationLabel = [[UILabel alloc] init];
        _durationLabel.font = [ILTheme regularFont:13];
        _durationLabel.textColor = [ILTheme secondaryText];
        _durationLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_durationLabel];
        _moreButton = [UIButton buttonWithType:UIButtonTypeSystem];
        _moreButton.tintColor = [ILTheme secondaryText];
        [_moreButton setImage:[ILTheme icon:@"more" size:20] forState:UIControlStateNormal];
        [_moreButton addTarget:self action:@selector(onMoreTapped) forControlEvents:UIControlEventTouchUpInside];
        _moreButton.hidden = YES;
        [self.contentView addSubview:_moreButton];
    }
    return self;
}

- (void)onMoreTapped {
    if (self.onMore) self.onMore();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    _artView.frame = CGRectMake(16, (h - 48) / 2.0, 48, 48);
    CGFloat rightEdge = w - 16;
    if (!_moreButton.hidden) {
        _moreButton.frame = CGRectMake(w - 6 - 36, (h - 36) / 2.0, 36, 36);
        rightEdge = w - 6 - 36 - 2;
    }
    CGFloat durW = 46;
    _durationLabel.frame = CGRectMake(rightEdge - durW, 0, durW, h);
    CGFloat textX = 16 + 48 + 12;
    CGFloat textW = rightEdge - durW - 6 - textX;
    if (textW < 40) textW = 40;
    _titleLabel.frame = CGRectMake(textX, h / 2.0 - 21, textW, 21);
    _subtitleLabel.frame = CGRectMake(textX, h / 2.0 + 1, textW, 18);
}

- (void)setCurrentTrack:(BOOL)current {
    UIColor *c = current ? [ILTheme accentColor] : [ILTheme textColor];
    self.titleLabel.textColor = c;
    self.subtitleLabel.textColor = current ? [ILTheme accentColor] : [ILTheme secondaryText];
    self.durationLabel.textColor = current ? [ILTheme accentColor] : [ILTheme secondaryText];
}

- (void)configureWithTrack:(ILTrack *)track {
    [self configureWithTrack:track showMore:NO onMore:nil];
}

- (void)applyTrackFields:(ILTrack *)track {
    self.titleLabel.text = track.title;
    self.subtitleLabel.text = track.artist;
    self.durationLabel.text = [ILTheme formatDuration:track.duration];
    self.backgroundColor = [ILTheme cellBackground];
    self.currentVideoId = track.videoId;
    self.currentURLString = [ILArtwork thumbForVideoId:track.videoId];
    self.artView.image = [ILArtwork placeholderArtwork];
    NSString *vid = track.videoId;
    NSString *urlStr = self.currentURLString;
    [[ILArtwork class] imageForURLString:urlStr completion:^(UIImage *image) {
        if (image && [self.currentVideoId isEqualToString:vid] && [self.currentURLString isEqualToString:urlStr]) {
            self.artView.image = image;
        }
    }];
}

- (void)configureWithTrack:(ILTrack *)track showMore:(BOOL)showMore onMore:(void (^)(void))onMore {
    [self setCurrentTrack:NO];
    self.onMore = onMore;
    self.moreButton.hidden = !showMore;
    [self applyTrackFields:track];
    [self setNeedsLayout];
}

@end

@interface ILPlaylistCell ()
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, copy) NSString *currentURLString;
@end

@implementation ILPlaylistCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.layer.cornerRadius = 4;
        _coverView.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
        [self.contentView addSubview:_coverView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme semiboldFont:17];
        _titleLabel.textColor = [ILTheme textColor];
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:13];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        [self.contentView addSubview:_subtitleLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    _coverView.frame = CGRectMake(16, (h - 56) / 2.0, 56, 56);
    CGFloat textX = 16 + 56 + 12;
    _titleLabel.frame = CGRectMake(textX, h / 2.0 - 23, w - textX - 24, 22);
    _subtitleLabel.frame = CGRectMake(textX, h / 2.0 + 1, w - textX - 24, 18);
}

- (void)configureWithPlaylist:(ILPlaylist *)playlist {
    self.backgroundColor = [ILTheme cellBackground];
    self.titleLabel.textColor = [ILTheme textColor];
    self.titleLabel.text = playlist.title;
    if (playlist.trackCount > 0) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"Плейлист • %ld %@", (long)playlist.trackCount, [self songsWord:playlist.trackCount]];
    } else if (playlist.author.length) {
        self.subtitleLabel.text = [NSString stringWithFormat:@"Плейлист • %@", playlist.author];
    } else {
        self.subtitleLabel.text = @"Плейлист";
    }
    NSString *urlStr = playlist.coverURLString ?: @"";
    self.currentURLString = urlStr;
    if (playlist.isLiked || urlStr.length == 0) {
        self.coverView.image = playlist.isLiked ? [ILArtwork likedPlaceholder] : [ILArtwork placeholderArtwork];
        return;
    }
    self.coverView.image = [ILArtwork placeholderArtwork];
    [[ILArtwork class] imageForURLString:urlStr completion:^(UIImage *image) {
        if (image && [self.currentURLString isEqualToString:urlStr]) {
            self.coverView.image = image;
        }
    }];
}

- (NSString *)songsWord:(NSInteger)n {
    NSInteger m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return @"песня";
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return @"песни";
    return @"песен";
}

@end
