#import "RDBookCache.h"
#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Reads one EPUB without a web view: chapters become native text (RDTextFlow), are laid out in
/// pages with TextKit (RDTextChapter) and turned with a page curl. The reading position is the same
/// chapter + text offset the web reader saves.
@interface RDNativeReaderViewController
    : UIViewController <UIPageViewControllerDataSource, UIPageViewControllerDelegate,
                        UIGestureRecognizerDelegate>
- (instancetype)initWithLibrary:(RDLibrary *)library book:(RDBook *)book cache:(RDBookCache *)cache;
@end
