#import <UIKit/UIKit.h>

/// The two handles at the ends of a selection: a dot and a stem that are dragged to take in more
/// words or fewer. They live in `container` (the reader's view) and are placed from the rectangle
/// of the first and last lines of the selection, in the container's coordinates.
@interface RDSelectionHandles : NSObject
- (instancetype)initWithContainer:(UIView *)container;
@property (nonatomic, strong) UIColor *colour;
/// A handle was touched: `start` is YES for the one at the beginning of the selection.
@property (nonatomic, copy) void (^onBegan)(BOOL start);
/// The finger moved: `point` is where on the text it means (the middle of a line, not the dot), in
/// the container's coordinates.
@property (nonatomic, copy) void (^onMoved)(BOOL start, CGPoint point);
@property (nonatomic, copy) void (^onEnded)(void);
/// Puts the handles on a selection that begins on line `first` and ends on line `last` (they may be
/// the same line).
- (void)showFirstLine:(CGRect)first lastLine:(CGRect)last;
- (void)hide;
@end
