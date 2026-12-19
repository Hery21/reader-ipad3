#import <UIKit/UIKit.h>

/// The floating menu over a selection or a highlight: a dark rounded bar of words (Highlight, Note,
/// Define, Copy, Remove...) and, after a divider, the five highlight colours as dots. Touching a
/// dot chooses that colour. It sits above the anchor (below if there is no room) with a small
/// pointer.
@interface RDSelectionMenu : UIView
/// Shows the menu in `container`, pointing at `anchor` (in the container's coordinates). `items`
/// are the words, `onItem` gets the one tapped; `onColour` gets the colour index of a dot tapped;
/// `activeColour` (NSNotFound for none) is drawn ringed.
+ (RDSelectionMenu *)showInView:(UIView *)container
                         anchor:(CGRect)anchor
                          items:(NSArray<NSString *> *)items
                   activeColour:(NSUInteger)activeColour
                         onItem:(void (^)(NSString *item))onItem
                       onColour:(void (^)(NSUInteger colour))onColour;
- (void)dismiss;
@end
