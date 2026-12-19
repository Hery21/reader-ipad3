#import "RDAnnotationStore.h"
#import "RDEPUBPackage.h"
#import <UIKit/UIKit.h>

/// A book's highlights, notes and bookmarks in reading order. Picking one closes the list and
/// calls `onSelect` with where it is; swiping one away calls `onDelete`.
@interface RDAnnotationsViewController : UITableViewController
- (instancetype)initWithAnnotations:(NSArray *)annotations
                           contents:(NSArray<RDEPUBTOCEntry *> *)contents
                           onSelect:(void (^)(RDLocation *location))onSelect
                           onDelete:(void (^)(id annotation))onDelete;
@end
