#import <UIKit/UIKit.h>

@interface ILArtwork : NSObject
+ (void)imageForURLString:(NSString *)urlString completion:(void (^)(UIImage *image))completion;
+ (NSString *)thumbForVideoId:(NSString *)videoId;
+ (NSString *)largeThumbForVideoId:(NSString *)videoId;
+ (UIImage *)placeholderArtwork;
+ (UIImage *)likedPlaceholder;
@end
