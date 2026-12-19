#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// The library page: a greeting, search, grid or list of books, a "Continue reading" card for the
/// book in progress, sorting and filtering, in a light or dark theme. Tapping a book opens it;
/// holding one offers to delete it.
@interface RDLibraryViewController : UICollectionViewController
- (instancetype)initWithLibrary:(RDLibrary *)library cache:(RDBookCache *)cache;
@end
