#import "RDReaderSettings.h"
#import <UIKit/UIKit.h>

/// The reader's look: theme, text size, line spacing, margins, brightness and font. Every change
/// calls `onChange` at once with the new settings, so the page behind can follow.
@interface RDSettingsViewController : UITableViewController
- (instancetype)initWithSettings:(RDReaderSettings *)settings
                        onChange:(void (^)(RDReaderSettings *settings))onChange;
@end
