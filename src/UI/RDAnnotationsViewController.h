#import "RDAnnotationStore.h"
#import "RDEPUBPackage.h"
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A book's highlights, notes and bookmarks in reading order (for a PDF: bookmarks and pins, with
/// `contents` nil so places read as pages). Picking one closes the list and
/// calls `onSelect` with where it is; swiping one away calls `onDelete`.
@interface RDAnnotationsViewController : UITableViewController
- (instancetype)initWithAnnotations:(NSArray *)annotations
                           contents:(nullable NSArray<RDEPUBTOCEntry *> *)contents
                           onSelect:(void (^)(RDLocation *location))onSelect
                           onDelete:(void (^)(id annotation))onDelete;
@end

NS_ASSUME_NONNULL_END
