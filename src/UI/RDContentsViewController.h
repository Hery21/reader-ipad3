#import "RDEPUBPackage.h"
#import "RDReaderSettings.h"
#import <UIKit/UIKit.h>

/// The table of contents: entries indented by level; picking one calls `onSelect`.
@interface RDContentsViewController : UITableViewController
/// Dresses the list in the reading theme (call before it is shown).
- (void)useTheme:(RDReaderTheme *)theme;
- (instancetype)initWithEntries:(NSArray<RDEPUBTOCEntry *> *)entries
              currentSpineIndex:(NSUInteger)spineIndex
                       onSelect:(void (^)(RDEPUBTOCEntry *entry))onSelect;
@end
