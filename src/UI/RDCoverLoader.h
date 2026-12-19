#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Makes the cover pictures of the library screen off the main thread: the book's own cover image,
/// the first page of a PDF, or a flat drawn stand-in, shrunk to the size asked for and given
/// rounded corners. Kept in a cache.
@interface RDCoverLoader : NSObject
- (instancetype)initWithLibrary:(RDLibrary *)library;
/// Calls `done` on the main thread with the cover (at once if it is cached).
- (void)coverForBook:(RDBook *)book
                size:(CGSize)size
              corner:(CGFloat)corner
                done:(void (^)(UIImage *cover))done;
- (void)forgetBook:(RDBook *)book;
@end
