#import <UIKit/UIKit.h>

/// A slider for dragging through a book's pages. While a finger is on it a bubble above the knob
/// shows the page number and, once it has been drawn, a small picture of that page; lifting the
/// finger goes to that page.
@interface RDPageScrubber : UIView
/// Along the right edge (top is the first page) for a vertical scroll; along the bottom (left is
/// the first page) otherwise.
@property (nonatomic) BOOL vertical;
@property (nonatomic) NSUInteger pageCount;
/// Where the knob rests (the page being read); ignored while a finger is down.
@property (nonatomic) NSUInteger page;
@property (nonatomic, readonly) BOOL dragging;
/// The page the finger is over (valid while `dragging`).
@property (nonatomic, readonly) NSUInteger touchedPage;
/// Called when the finger lands or moves to another page, and when it lifts.
@property (nonatomic, copy) void (^onMove)(NSUInteger page);
@property (nonatomic, copy) void (^onLift)(NSUInteger page);
/// The picture for the bubble, if the finger is still on `page`.
- (void)showPreview:(UIImage *)image forPage:(NSUInteger)page;
/// Colours: the track is `ink` faintly, the filled part and knob `accent`, the bubble and the bar
/// behind are `paper`.
- (void)useInk:(UIColor *)ink paper:(UIColor *)paper accent:(UIColor *)accent;
@end
