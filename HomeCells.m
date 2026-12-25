#import "HomeCells.h"
#import "Theme.h"
#import "Artwork.h"

#pragma mark - Card

#pragma mark - Card

@implementation ILHomeCardView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _cover = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 150, 150)];
        _cover.contentMode = UIViewContentModeScaleAspectFill;
        _cover.clipsToBounds = YES;
        _cover.layer.cornerRadius = 6;
        _cover.backgroundColor = [ILTheme placeholderBackgroundColor];
        [self addSubview:_cover];
        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(116, 116, 28, 28)];
        badge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        badge.layer.cornerRadius = 14;
        UIImageView *playIcon = [[UIImageView alloc] initWithFrame:CGRectMake(8, 7, 12, 14)];
        playIcon.image = [ILTheme icon:@"play" size:14];
        playIcon.tintColor = [UIColor whiteColor];
        [badge addSubview:playIcon];
        [_cover addSubview:badge];
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 156, 150, 34)];
        _titleLabel.font = [ILTheme semiboldFont:14];
        _titleLabel.textColor = [ILTheme textColor];
        _titleLabel.numberOfLines = 2;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 193, 150, 16)];
        _subtitleLabel.font = [ILTheme regularFont:12];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        _subtitleLabel.numberOfLines = 1;
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_subtitleLabel];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)handleTap {
    if (self.onTap) self.onTap();
}

- (void)configureWithItem:(ILHomeItem *)item {
    self.titleLabel.text = item.title;
    self.subtitleLabel.text = [item.subtitle stringByReplacingOccurrencesOfString:@" • " withString:@" · "];
    NSString *urlStr = item.coverURLString ?: @"";
    if (urlStr.length == 0 && item.videoId.length == 11) urlStr = [ILArtwork largeThumbForVideoId:item.videoId];
    self.currentURL = urlStr;
    self.cover.image = [ILArtwork placeholderArtwork];
    if (urlStr.length == 0) return;
    NSString *key = urlStr;
    __weak ILHomeCardView *weak = self;
    [ILArtwork imageForURLString:key completion:^(UIImage *image) {
        if (image && [weak.currentURL isEqualToString:key]) weak.cover.image = image;
    }];
}

@end

#pragma mark - Shelf cell

@implementation ILHomeShelfCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [ILTheme cellBackground];
        _scroll = [[UIScrollView alloc] initWithFrame:self.contentView.bounds];
        _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _scroll.showsHorizontalScrollIndicator = NO;
        _scroll.alwaysBounceHorizontal = YES;
        _scroll.scrollsToTop = NO;
        [self.contentView addSubview:_scroll];
    }
    return self;
}

- (void)configureWithShelf:(ILHomeShelf *)shelf onSelect:(void (^)(NSInteger))onSelect {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    CGFloat x = 20;
    CGFloat cardW = 150, gap = 12;
    NSInteger i = 0;
    for (ILHomeItem *item in shelf.items) {
        ILHomeCardView *card = [[ILHomeCardView alloc] initWithFrame:CGRectMake(x, 0, cardW, 214)];
        [card configureWithItem:item];
        NSInteger idx = i;
        card.onTap = ^{ if (onSelect) onSelect(idx); };
        [self.scroll addSubview:card];
        x += cardW + gap;
        i++;
    }
    self.scroll.contentSize = CGSizeMake(MAX(x - gap + 16, self.scroll.bounds.size.width), 214);
    self.scroll.contentOffset = CGPointZero;
}

@end

