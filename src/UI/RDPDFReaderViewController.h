#import "RDLibrary.h"
#import <UIKit/UIKit.h>

/// Reads a PDF: its pages in one vertical column, or one page at a time turned with a curl or a
/// slide (the reader's page turn setting); pinch to zoom. Each page is drawn whole into a picture
/// on one background queue, the page on screen first; drawn pages are kept in a cache. The place
/// (page and how far down it) is saved like an EPUB's.
@interface RDPDFReaderViewController
    : UIViewController <UIScrollViewDelegate, UIPageViewControllerDataSource,
                        UIPageViewControllerDelegate>
- (instancetype)initWithLibrary:(RDLibrary *)library book:(RDBook *)book;
@end
