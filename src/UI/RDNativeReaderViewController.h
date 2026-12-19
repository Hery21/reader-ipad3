#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Reads one EPUB without a web view: chapters become native text (RDTextFlow), are laid out in
/// pages with TextKit (RDTextChapter) and turned with a page curl or slide, or stacked in one
/// continuous scroll. The reading position is a chapter + text offset.
@interface RDNativeReaderViewController
    : UIViewController <UIPageViewControllerDataSource, UIPageViewControllerDelegate,
                        UIGestureRecognizerDelegate, UIScrollViewDelegate>
- (instancetype)initWithLibrary:(RDLibrary *)library book:(RDBook *)book cache:(RDBookCache *)cache;
@end
