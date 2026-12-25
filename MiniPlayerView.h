#import <UIKit/UIKit.h>
#import "Models.h"

extern const CGFloat ILMiniPlayerHeight;

@interface ILMiniPlayerView : UIView
@property (nonatomic, copy) void (^onTap)(void);
- (void)refresh;
@end
