#import <UIKit/UIKit.h>
#import "Models.h"

@interface ILHomeCardView : UIView
@property (nonatomic, strong) UIImageView *cover;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, copy) NSString *currentURL;
@property (nonatomic, copy) void (^onTap)(void);
- (void)configureWithItem:(ILHomeItem *)item;
@end

@interface ILHomeShelfCell : UITableViewCell
@property (nonatomic, strong) UIScrollView *scroll;
- (void)configureWithShelf:(ILHomeShelf *)shelf onSelect:(void (^)(NSInteger index))onSelect;
@end
