#import "RDPDFDocument.h"
#import "RDReaderSettings.h"
#import <UIKit/UIKit.h>

/// Every page of a PDF as a thumbnail, bookmarked ones marked. Tapping one calls `onSelect`.
/// Thumbnails are drawn on `queue` (the reader's), so one PDF is never drawn by two threads at
/// once.
@interface RDPDFPagesViewController : UICollectionViewController
- (instancetype)initWithDocument:(RDPDFDocument *)document
                           queue:(dispatch_queue_t)queue
                           theme:(RDReaderTheme *)theme
                     currentPage:(NSUInteger)currentPage
                      bookmarked:(NSIndexSet *)bookmarked
                        onSelect:(void (^)(NSUInteger page))onSelect;
@end
