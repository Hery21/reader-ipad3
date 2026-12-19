#import <UIKit/UIKit.h>

/// The library's collection view. While the search field is being typed in, it refuses UIKit's own
/// scrolling (UIKit would otherwise slide the page to put the field "above the keyboard", though
/// the field is already in view); the reader's own dragging still works.
@interface RDLibraryCollectionView : UICollectionView
@property (nonatomic) BOOL holdOffset;
/// Moves the content for real, whatever `holdOffset` says (for the page's own layout).
- (void)moveContentTo:(CGPoint)offset;
@end
