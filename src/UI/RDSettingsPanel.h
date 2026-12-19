#import "RDReaderSettings.h"
#import <UIKit/UIKit.h>

/// The reader's settings as a card under the Aa button, in the reading theme's own colours: theme
/// swatches, text size, line spacing, margins, brightness, page turn and font. The page behind is
/// not dimmed, so it can be watched changing; a tap outside the card closes it. For a fixed layout
/// (a PDF) only theme, brightness and page turn are offered.
@interface RDSettingsPanel : UIView
+ (RDSettingsPanel *)showInView:(UIView *)container
                         anchor:(CGRect)anchor
                       settings:(RDReaderSettings *)settings
                    fixedLayout:(BOOL)fixedLayout
                       onChange:(void (^)(RDReaderSettings *settings))onChange
                        onClose:(void (^)(void))onClose;
- (void)dismiss;
@end
