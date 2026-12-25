#import <UIKit/UIKit.h>

@interface ILTheme : NSObject
+ (UIColor *)accentColor;
+ (UIColor *)background;
+ (UIColor *)cellBackground;
+ (UIColor *)textColor;
+ (UIColor *)groupedBackground;
+ (UIColor *)secondaryText;
+ (UIColor *)separatorColor;
+ (UIFont *)titleFont;
+ (UIFont *)boldFont:(CGFloat)size;
+ (UIFont *)regularFont:(CGFloat)size;
+ (UIFont *)semiboldFont:(CGFloat)size;
+ (NSString *)formatDuration:(NSInteger)seconds;
+ (NSString *)formatBytes:(unsigned long long)bytes;
+ (UIImage *)icon:(NSString *)name size:(CGFloat)size;
@end
