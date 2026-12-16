#import "RDEPUBPackage.h"
#import <UIKit/UIKit.h>

/// The table of contents: entries indented by level; picking one calls `onSelect`.
@interface RDContentsViewController : UITableViewController
- (instancetype)initWithEntries:(NSArray<RDEPUBTOCEntry *> *)entries
              currentSpineIndex:(NSUInteger)spineIndex
                       onSelect:(void (^)(RDEPUBTOCEntry *entry))onSelect;
@end
