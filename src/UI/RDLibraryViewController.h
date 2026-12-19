#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// The library: a grid of covers with title and progress, sorted by last read, title or date added.
/// Tapping a book opens it; holding one offers to delete it.
@interface RDLibraryViewController : UICollectionViewController
- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache;
@end
