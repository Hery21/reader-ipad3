#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// A plain list of the books, newest read first. (The cover grid comes later.)
@interface RDBookListViewController : UITableViewController
- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache;
@end
