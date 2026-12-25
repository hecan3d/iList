#import "Artwork.h"
#import "Theme.h"

@interface ILArtwork ()
@property (nonatomic, strong) NSCache *cache;
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation ILArtwork

+ (instancetype)shared {
    static ILArtwork *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        inst = [ILArtwork new];
        inst.cache = [[NSCache alloc] init];
        inst.cache.countLimit = 250;
        inst.session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration defaultSessionConfiguration]];
    });
    return inst;
}

+ (NSString *)thumbForVideoId:(NSString *)videoId {
    if (videoId.length != 11) return @"";
    return [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/mqdefault.jpg", videoId];
}

+ (NSString *)largeThumbForVideoId:(NSString *)videoId {
    if (videoId.length != 11) return @"";
    return [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/maxresdefault.jpg", videoId];
}

+ (void)imageForURLString:(NSString *)urlString completion:(void (^)(UIImage *image))completion {
    if (urlString.length == 0) { if (completion) completion(nil); return; }
    ILArtwork *s = [ILArtwork shared];
    UIImage *cached = [s.cache objectForKey:urlString];
    if (cached) { if (completion) completion(cached); return; }
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { if (completion) completion(nil); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 15;
    [[s.session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        UIImage *img = nil;
        if (data.length) img = [UIImage imageWithData:data];
        if (img) {
            [s.cache setObject:img forKey:urlString];
            dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(img); });
            return;
        }
        // fallback: maxresdefault -> mqdefault
        if ([urlString containsString:@"/maxresdefault.jpg"]) {
            NSString *alt = [urlString stringByReplacingOccurrencesOfString:@"/maxresdefault.jpg" withString:@"/mqdefault.jpg"];
            UIImage *altCached = [s.cache objectForKey:alt];
            if (altCached) { dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(altCached); }); return; }
            [[s.session dataTaskWithURL:[NSURL URLWithString:alt] completionHandler:^(NSData *d2, NSURLResponse *r2, NSError *e2) {
                UIImage *img2 = d2.length ? [UIImage imageWithData:d2] : nil;
                if (img2) [s.cache setObject:img2 forKey:alt];
                dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(img2); });
            }] resume];
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(nil); });
    }] resume];
}

+ (UIImage *)artworkWithColors:(NSArray<UIColor *> *)colors iconColor:(UIColor *)iconColor {
    CGSize size = CGSizeMake(300, 300);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = YES;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8];
        for (int i = 0; i < 2; i++) {
            UIColor *col = colors[i];
            [col getRed:&comps[i * 4] green:&comps[i * 4 + 1] blue:&comps[i * 4 + 2] alpha:&comps[i * 4 + 3]];
        }
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(c, grad, CGPointMake(0, 0), CGPointMake(size.width, size.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);
        UIImage *note = [ILTheme icon:@"music" size:120];
        note = [note imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        UIGraphicsImageRenderer *r2 = nil; (void)r2;
        CGContextSaveGState(c);
        CGContextTranslateCTM(c, 90, 90);
        // draw icon by tinting via clip: simpler draw using UIImage drawInRect with template tint through UIGraphicsImageRenderer context not possible;
        CGContextRestoreGState(c);
        [iconColor setFill];
        // draw music note manually
        CGContextSetFillColorWithColor(c, iconColor.CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(96, 176, 46, 34));
        CGContextSetStrokeColorWithColor(c, iconColor.CGColor);
        CGContextSetLineWidth(c, 12);
        CGContextSetLineCap(c, kCGLineCapRound);
        CGContextMoveToPoint(c, 138, 190);
        CGContextAddLineToPoint(c, 138, 86);
        CGContextAddCurveToPoint(c, 166, 92, 186, 106, 186, 136);
        CGContextStrokePath(c);
        (void)note;
    }];
}

+ (UIImage *)placeholderArtwork {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = [self artworkWithColors:@[[UIColor colorWithRed:0.93 green:0.93 blue:0.95 alpha:1], [UIColor colorWithRed:0.85 green:0.85 blue:0.88 alpha:1]]
                            iconColor:[UIColor colorWithWhite:0.62 alpha:1]];
    });
    return img;
}

+ (UIImage *)likedPlaceholder {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = [self artworkWithColors:@[[UIColor colorWithRed:1.0 green:0.30 blue:0.42 alpha:1], [UIColor colorWithRed:0.90 green:0.12 blue:0.36 alpha:1]]
                            iconColor:[UIColor whiteColor]];
    });
    return img;
}

@end
