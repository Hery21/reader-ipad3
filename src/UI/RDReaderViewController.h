#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Reads one EPUB: a web view showing a chapter at a time, scrolled or paged, with the reading
/// position saved.
@interface RDReaderViewController : UIViewController <UIWebViewDelegate>
- (instancetype)initWithLibrary:(RDLibrary *)library book:(RDBook *)book cache:(RDBookCache *)cache;
@end
