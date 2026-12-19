#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Makes the cover pictures of the library screen off the main thread: the book's own cover image,
/// the first page of a PDF, or a flat drawn stand-in. Each is made once and saved as a small JPEG,
/// so later launches only decode that.
@interface RDCoverLoader : NSObject
- (instancetype)initWithLibrary:(RDLibrary *)library;
/// Calls `done` on the main thread with the cover (at once if it is in memory). Every cover is the
/// same size (2:3); show it scaled to fit. Asking again while one is being made just waits for it.
- (void)coverForBook:(RDBook *)book done:(void (^)(UIImage *cover))done;
- (void)forgetBook:(RDBook *)book;
@end
