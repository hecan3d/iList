#import <UIKit/UIKit.h>

@interface LoginWebViewController : UIViewController
@property (nonatomic, copy) void (^onFinished)(void);
@end
