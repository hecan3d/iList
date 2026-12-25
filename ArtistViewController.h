#import "BaseTableViewController.h"

@interface ArtistViewController : ILTableViewController
- (instancetype)initWithBrowseId:(NSString *)browseId name:(NSString *)name thumbURL:(NSString *)thumbURL;
@end
