#import <UIKit/UIKit.h>

/// Writes or edits the note on a highlight. Save calls `onSave` with the text (empty removes the
/// note); Cancel changes nothing. It closes itself.
@interface RDNoteViewController : UIViewController
- (instancetype)initWithQuote:(NSString *)quote
                         note:(NSString *)note
                       onSave:(void (^)(NSString *text))onSave;
@end
