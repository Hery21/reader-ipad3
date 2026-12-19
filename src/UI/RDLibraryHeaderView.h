#import "RDLibrary.h"
#import "RDLibraryTheme.h"
#import <UIKit/UIKit.h>

/// The top of the library page: greeting, search, view and sort/filter buttons, the "Continue
/// reading" card (when there is a book in progress) and the "Your books" heading. It scrolls with
/// the books, so it is a plain view the controller places above them.
@interface RDLibraryHeaderView : UIView
@property (nonatomic, readonly) UITextField *searchField;
/// One button for both views: it shows the icon of the view it switches to.
@property (nonatomic, readonly) UIButton *viewModeButton;
@property (nonatomic, readonly) UIButton *filterButton;
@property (nonatomic, readonly) UIButton *themeButton;
/// The featured card (a control: touch it to continue) and the button on it.
@property (nonatomic, readonly) UIControl *featuredCard;
@property (nonatomic, readonly) UIButton *continueButton;
@property (nonatomic, readonly) UIImageView *featuredCoverView;

@property (nonatomic, copy) NSString *greeting;
@property (nonatomic, copy) NSString *countText; // "24 books"
@property (nonatomic) BOOL listMode;
/// A sort or filter other than the default is on: shows a dot on the filter button.
@property (nonatomic) BOOL customised;
/// Up to four short lines of facts about the book on the card, and a quote from its last highlight
/// (nil for none): shown between the title and the ring when there is room.
- (void)setFeaturedLines:(NSArray<NSString *> *)lines quote:(NSString *)quote;
/// The book on the card, or nil to hide the card.
@property (nonatomic, strong) RDBook *featuredBook;

- (void)applyTheme:(RDLibraryTheme *)theme;
/// Animates the sun/moon button from its old picture to the one it now has.
- (void)animateThemeIconFrom:(UIImage *)old;
/// Lays everything out for a page `width` wide and returns the height it needs.
- (CGFloat)layoutForWidth:(CGFloat)width;
@end
