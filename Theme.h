#import <UIKit/UIKit.h>

extern NSString *const ILThemeChangedNotification;

@interface ILTheme : NSObject
+ (BOOL)darkMode;
+ (void)setDarkMode:(BOOL)dark;
+ (NSInteger)accentIndex;
+ (void)setAccentIndex:(NSInteger)index;
+ (NSArray<NSString *> *)accentNames;

+ (UIColor *)accentColor;
+ (UIColor *)background;
+ (UIColor *)cellBackground;
+ (UIColor *)textColor;
+ (UIColor *)groupedBackground;
+ (UIColor *)secondaryText;
+ (UIColor *)separatorColor;
+ (UIColor *)chipBackgroundColor;
+ (UIColor *)sliderTrackColor;
+ (UIColor *)placeholderBackgroundColor;
+ (void)applyAppearance;

+ (UIFont *)titleFont;
+ (UIFont *)boldFont:(CGFloat)size;
+ (UIFont *)regularFont:(CGFloat)size;
+ (UIFont *)semiboldFont:(CGFloat)size;
+ (NSString *)formatDuration:(NSInteger)seconds;
+ (NSString *)formatBytes:(unsigned long long)bytes;
+ (UIImage *)icon:(NSString *)name size:(CGFloat)size;
@end
