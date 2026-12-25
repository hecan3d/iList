#import "Theme.h"
#import "Localization.h"

NSString *const ILThemeChangedNotification = @"ILThemeChangedNotification";

@implementation ILTheme

+ (BOOL)darkMode {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"il_dark"];
}

+ (void)setDarkMode:(BOOL)dark {
    [[NSUserDefaults standardUserDefaults] setBool:dark forKey:@"il_dark"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:ILThemeChangedNotification object:nil];
    });
}

+ (NSInteger)accentIndex {
    NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:@"il_accent"];
    if (v < 0 || v > 5) v = 0;
    return v;
}

+ (void)setAccentIndex:(NSInteger)index {
    if (index < 0 || index > 5) index = 0;
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:@"il_accent"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:ILThemeChangedNotification object:nil];
    });
}

+ (NSArray<UIColor *> *)palette {
    static NSArray<UIColor *> *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        p = @[
            [UIColor colorWithRed:0.976 green:0.176 blue:0.333 alpha:1.0], // pink-red (iOS 12 Music)
            [UIColor colorWithRed:1.000 green:0.231 blue:0.188 alpha:1.0], // red
            [UIColor colorWithRed:1.000 green:0.584 blue:0.000 alpha:1.0], // orange
            [UIColor colorWithRed:0.204 green:0.780 blue:0.349 alpha:1.0], // green
            [UIColor colorWithRed:0.000 green:0.478 blue:1.000 alpha:1.0], // blue
            [UIColor colorWithRed:0.686 green:0.322 blue:0.871 alpha:1.0], // purple
        ];
    });
    return p;
}

+ (NSArray<NSString *> *)accentNames {
    return @[ILTR(@"Розовый"), ILTR(@"Красный"), ILTR(@"Оранжевый"), ILTR(@"Зелёный"), ILTR(@"Синий"), ILTR(@"Фиолетовый")];
}

+ (UIColor *)accentColor {
    return [self palette][(NSUInteger)[self accentIndex]];
}

+ (UIColor *)background {
    return [self darkMode] ? [UIColor colorWithRed:0.043 green:0.043 blue:0.047 alpha:1.0] : [UIColor whiteColor];
}
+ (UIColor *)cellBackground {
    return [self darkMode] ? [UIColor colorWithRed:0.110 green:0.110 blue:0.118 alpha:1.0] : [UIColor whiteColor];
}
+ (UIColor *)textColor {
    return [self darkMode] ? [UIColor whiteColor] : [UIColor blackColor];
}

+ (UIColor *)groupedBackground {
    return [self darkMode] ? [UIColor colorWithRed:0.043 green:0.043 blue:0.047 alpha:1.0]
                          : [UIColor colorWithRed:0.937 green:0.937 blue:0.957 alpha:1.0];
}

+ (UIColor *)secondaryText {
    return [self darkMode] ? [UIColor colorWithRed:0.60 green:0.60 blue:0.63 alpha:1.0]
                          : [UIColor colorWithRed:0.557 green:0.557 blue:0.576 alpha:1.0];
}

+ (UIColor *)separatorColor {
    return [self darkMode] ? [UIColor colorWithRed:0.22 green:0.22 blue:0.24 alpha:1.0]
                          : [UIColor colorWithRed:0.78 green:0.78 blue:0.80 alpha:1.0];
}

+ (UIColor *)chipBackgroundColor {
    return [self darkMode] ? [UIColor colorWithRed:0.17 green:0.17 blue:0.18 alpha:1.0]
                          : [UIColor colorWithRed:0.949 green:0.949 blue:0.969 alpha:1.0];
}

+ (UIColor *)sliderTrackColor {
    return [self darkMode] ? [UIColor colorWithRed:0.24 green:0.24 blue:0.26 alpha:1.0]
                          : [UIColor colorWithRed:0.82 green:0.82 blue:0.84 alpha:1.0];
}

+ (UIColor *)placeholderBackgroundColor {
    return [self darkMode] ? [UIColor colorWithRed:0.17 green:0.17 blue:0.18 alpha:1.0]
                          : [UIColor colorWithRed:0.90 green:0.90 blue:0.92 alpha:1.0];
}

+ (void)applyAppearance {
    BOOL dark = [self darkMode];
    UIColor *barBg = [self cellBackground];
    UINavigationBar *nav = [UINavigationBar appearance];
    [nav setBarStyle:dark ? UIBarStyleBlack : UIBarStyleDefault];
    [nav setBarTintColor:barBg];
    [nav setTintColor:[self accentColor]];
    [nav setTranslucent:NO];
    [nav setShadowImage:[UIImage new]];
    [nav setBackgroundImage:[UIImage new] forBarMetrics:UIBarMetricsDefault];
    [nav setTitleTextAttributes:@{NSForegroundColorAttributeName: [self textColor], NSFontAttributeName: [self semiboldFont:17]}];
    if (@available(iOS 11.0, *)) {
        [nav setLargeTitleTextAttributes:@{NSForegroundColorAttributeName: [self textColor],
                                           NSFontAttributeName: [UIFont systemFontOfSize:34 weight:UIFontWeightBold]}];
    }
    UITabBar *tab = [UITabBar appearance];
    [tab setBarStyle:dark ? UIBarStyleBlack : UIBarStyleDefault];
    [tab setTintColor:[self accentColor]];
    if (@available(iOS 10.0, *)) {
        [tab setUnselectedItemTintColor:[self secondaryText]];
    }
    [tab setTranslucent:YES];
    [tab setBarTintColor:barBg];
}

+ (UIFont *)titleFont { return [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]; }
+ (UIFont *)boldFont:(CGFloat)size { return [UIFont systemFontOfSize:size weight:UIFontWeightBold]; }
+ (UIFont *)regularFont:(CGFloat)size { return [UIFont systemFontOfSize:size weight:UIFontWeightRegular]; }
+ (UIFont *)semiboldFont:(CGFloat)size { return [UIFont systemFontOfSize:size weight:UIFontWeightSemibold]; }

+ (NSString *)formatDuration:(NSInteger)seconds {
    if (seconds <= 0) return @"";
    NSInteger s = seconds % 60, m = (seconds / 60) % 60, h = seconds / 3600;
    if (h > 0) return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)h, (long)m, (long)s];
    return [NSString stringWithFormat:@"%ld:%02ld", (long)m, (long)s];
}

+ (NSString *)formatBytes:(unsigned long long)bytes {
    if (bytes < 1024) return [NSString stringWithFormat:ILTR(@"%llu Б"), bytes];
    double kb = bytes / 1024.0;
    if (kb < 1024) return [NSString stringWithFormat:ILTR(@"%.0f КБ"), kb];
    double mb = kb / 1024.0;
    if (mb < 1024) return [NSString stringWithFormat:ILTR(@"%.1f МБ"), mb];
    return [NSString stringWithFormat:ILTR(@"%.2f ГБ"), mb / 1024.0];
}

+ (UIImage *)icon:(NSString *)name size:(CGFloat)size {
    // Иконки из Iconify (Ionicons / MDI): PNG 192px в бандле, ic_<name>.png
    NSString *file = [[NSBundle mainBundle] pathForResource:[NSString stringWithFormat:@"ic_%@", name] ofType:@"png"];
    if (file) {
        UIImage *src = [UIImage imageWithContentsOfFile:file];
        if (src) {
            UIGraphicsImageRendererFormat *bfmt = [UIGraphicsImageRendererFormat defaultFormat];
            bfmt.opaque = NO;
            UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:bfmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [src drawInRect:CGRectMake(0, 0, size, size)];
            }];
            return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    UIGraphicsImageRenderer *ren = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt];
    UIImage *img = [ren imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat s = size / 24.0;
        CGContextScaleCTM(c, s, s);
        CGContextSetRGBFillColor(c, 0, 0, 0, 1);
        CGContextSetRGBStrokeColor(c, 0, 0, 0, 1);
        CGContextSetLineCap(c, kCGLineCapRound);
        CGContextSetLineJoin(c, kCGLineJoinRound);
        if ([name isEqualToString:@"search"]) {
            CGContextSetLineWidth(c, 2.2);
            CGContextStrokeEllipseInRect(c, CGRectMake(3.5, 3.5, 13, 13));
            CGContextMoveToPoint(c, 15.2, 15.2);
            CGContextAddLineToPoint(c, 20.5, 20.5);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"library"]) {
            CGContextSetLineWidth(c, 2.2);
            for (int i = 0; i < 3; i++) {
                CGFloat y = 6 + i * 6;
                CGContextMoveToPoint(c, 9, y);
                CGContextAddLineToPoint(c, 20.5, y);
                CGContextStrokePath(c);
                CGContextFillEllipseInRect(c, CGRectMake(3.5, y - 1.3, 2.6, 2.6));
            }
        } else if ([name isEqualToString:@"account"]) {
            CGContextSetLineWidth(c, 2.0);
            CGContextStrokeEllipseInRect(c, CGRectMake(8, 3.5, 8, 8));
            CGContextMoveToPoint(c, 4, 20.5);
            CGContextAddCurveToPoint(c, 4, 16.2, 7.6, 14, 12, 14);
            CGContextAddCurveToPoint(c, 16.4, 14, 20, 16.2, 20, 20.5);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"play"]) {
            CGContextMoveToPoint(c, 7.5, 4.6);
            CGContextAddLineToPoint(c, 19.2, 12);
            CGContextAddLineToPoint(c, 7.5, 19.4);
            CGContextClosePath(c);
            CGContextSetLineWidth(c, 2.0);
            CGContextDrawPath(c, kCGPathFillStroke);
        } else if ([name isEqualToString:@"pause"]) {
            CGContextAddPath(c, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(5.6, 4.4, 4.2, 15.2) cornerRadius:1.3].CGPath);
            CGContextAddPath(c, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(14.2, 4.4, 4.2, 15.2) cornerRadius:1.3].CGPath);
            CGContextFillPath(c);
        } else if ([name isEqualToString:@"next"]) {
            CGContextMoveToPoint(c, 4.2, 5.2);
            CGContextAddLineToPoint(c, 14.2, 12);
            CGContextAddLineToPoint(c, 4.2, 18.8);
            CGContextClosePath(c);
            CGContextSetLineWidth(c, 1.6);
            CGContextDrawPath(c, kCGPathFillStroke);
            CGContextAddPath(c, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(15.8, 5.2, 2.6, 13.6) cornerRadius:1.0].CGPath);
            CGContextFillPath(c);
        } else if ([name isEqualToString:@"prev"]) {
            CGContextMoveToPoint(c, 19.8, 5.2);
            CGContextAddLineToPoint(c, 9.8, 12);
            CGContextAddLineToPoint(c, 19.8, 18.8);
            CGContextClosePath(c);
            CGContextSetLineWidth(c, 1.6);
            CGContextDrawPath(c, kCGPathFillStroke);
            CGContextAddPath(c, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(5.6, 5.2, 2.6, 13.6) cornerRadius:1.0].CGPath);
            CGContextFillPath(c);
        } else if ([name isEqualToString:@"chevronDown"]) {
            CGContextSetLineWidth(c, 2.4);
            CGContextMoveToPoint(c, 5, 8.5);
            CGContextAddLineToPoint(c, 12, 15.5);
            CGContextAddLineToPoint(c, 19, 8.5);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"music"]) {
            CGContextFillEllipseInRect(c, CGRectMake(4.5, 15.0, 7.2, 5.4));
            CGContextSetLineWidth(c, 1.9);
            CGContextMoveToPoint(c, 11.0, 17.4);
            CGContextAddLineToPoint(c, 11.0, 4.2);
            CGContextAddCurveToPoint(c, 15.5, 5.2, 18.5, 7.2, 18.5, 11.2);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"home"]) {
            CGContextSetLineWidth(c, 2.0);
            CGContextMoveToPoint(c, 3.2, 11.2);
            CGContextAddLineToPoint(c, 12, 3.8);
            CGContextAddLineToPoint(c, 20.8, 11.2);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 5.4, 10);
            CGContextAddLineToPoint(c, 5.4, 20.2);
            CGContextAddLineToPoint(c, 18.6, 20.2);
            CGContextAddLineToPoint(c, 18.6, 10);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 10, 20.2);
            CGContextAddLineToPoint(c, 10, 14.6);
            CGContextAddLineToPoint(c, 14, 14.6);
            CGContextAddLineToPoint(c, 14, 20.2);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"shuffle"]) {
            CGContextSetLineWidth(c, 2.0);
            CGContextMoveToPoint(c, 3, 7);
            CGContextAddLineToPoint(c, 6.8, 7);
            CGContextAddLineToPoint(c, 17.2, 17);
            CGContextAddLineToPoint(c, 20, 17);
            CGContextMoveToPoint(c, 16.8, 13.8);
            CGContextAddLineToPoint(c, 20.2, 17);
            CGContextAddLineToPoint(c, 16.8, 20.2);
            CGContextMoveToPoint(c, 3, 17);
            CGContextAddLineToPoint(c, 6.8, 17);
            CGContextAddLineToPoint(c, 17.2, 7);
            CGContextAddLineToPoint(c, 20, 7);
            CGContextMoveToPoint(c, 16.8, 3.8);
            CGContextAddLineToPoint(c, 20.2, 7);
            CGContextAddLineToPoint(c, 16.8, 10.2);
            CGContextStrokePath(c);
        } else if ([name isEqualToString:@"repeat"] || [name isEqualToString:@"repeatOne"]) {
            CGContextSetLineWidth(c, 2.0);
            // top loop with arrow
            CGContextMoveToPoint(c, 7, 3.2);
            CGContextAddLineToPoint(c, 10.4, 6.4);
            CGContextAddLineToPoint(c, 7, 9.6);
            CGContextMoveToPoint(c, 3.4, 10.4);
            CGContextAddLineToPoint(c, 3.4, 8.4);
            CGContextAddCurveToPoint(c, 3.4, 7.2, 4.4, 6.4, 5.6, 6.4);
            CGContextAddLineToPoint(c, 9.4, 6.4);
            // bottom loop with arrow
            CGContextMoveToPoint(c, 17, 20.8);
            CGContextAddLineToPoint(c, 13.6, 17.6);
            CGContextAddLineToPoint(c, 17, 14.4);
            CGContextMoveToPoint(c, 20.6, 13.6);
            CGContextAddLineToPoint(c, 20.6, 15.6);
            CGContextAddCurveToPoint(c, 20.6, 16.8, 19.6, 17.6, 18.4, 17.6);
            CGContextAddLineToPoint(c, 14.6, 17.6);
            CGContextStrokePath(c);
            if ([name isEqualToString:@"repeatOne"]) {
                CGContextSetLineWidth(c, 1.8);
                CGContextMoveToPoint(c, 12, 9.4);
                CGContextAddLineToPoint(c, 13.4, 8.6);
                CGContextAddLineToPoint(c, 13.4, 15.4);
                CGContextStrokePath(c);
            }
        } else if ([name isEqualToString:@"timer"]) {
            // crescent moon
            CGContextAddEllipseInRect(c, CGRectMake(3.6, 3.6, 16.8, 16.8));
            CGContextAddEllipseInRect(c, CGRectMake(9.2, 1.2, 16.2, 16.2));
            CGContextEOFillPath(c);
        } else if ([name isEqualToString:@"queue"]) {
            // play triangle + three lines
            CGContextMoveToPoint(c, 2.6, 5);
            CGContextAddLineToPoint(c, 8.4, 9);
            CGContextAddLineToPoint(c, 2.6, 13);
            CGContextClosePath(c);
            CGContextSetLineWidth(c, 1.4);
            CGContextDrawPath(c, kCGPathFillStroke);
            CGContextSetLineWidth(c, 2.0);
            for (int i = 0; i < 3; i++) {
                CGFloat y = 6 + i * 6;
                CGContextMoveToPoint(c, 11.5, y);
                CGContextAddLineToPoint(c, 21, y);
                CGContextStrokePath(c);
            }
        } else if ([name isEqualToString:@"signout"]) {
            CGContextSetLineWidth(c, 2.0);
            CGContextMoveToPoint(c, 12, 4.5);
            CGContextAddLineToPoint(c, 5.5, 4.5);
            CGContextAddLineToPoint(c, 5.5, 19.5);
            CGContextAddLineToPoint(c, 12, 19.5);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 10.5, 12);
            CGContextAddLineToPoint(c, 20, 12);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 16.5, 8);
            CGContextAddLineToPoint(c, 20.5, 12);
            CGContextAddLineToPoint(c, 16.5, 16);
            CGContextStrokePath(c);
        }
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@end
