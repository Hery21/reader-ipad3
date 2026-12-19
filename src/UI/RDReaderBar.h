#import <UIKit/UIKit.h>

/// The reader's top bar, drawn by the app: a rounded bar floating near the top of the page with a
/// "‹ Library" button, the book's title over a smaller line (the chapter, or the page), and round
/// icon buttons. It takes the reading theme's paper and ink, and an accent for what is switched on.
@interface RDReaderBar : UIView
@property (nonatomic, readonly) UIButton *backButton;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
/// Adds a round icon button on the right, after those added before it (left to right).
- (UIButton *)addToolWithIcon:(UIImage *)icon
                        label:(NSString *)label
                       target:(id)target
                       action:(SEL)action;
/// Puts a tool "on": its button filled with `color` (nil: off again).
- (void)setTool:(UIButton *)tool activeColor:(UIColor *)color;
- (void)useInk:(UIColor *)ink paper:(UIColor *)paper;
/// Shown (slid down and faded in) or hidden.
@property (nonatomic, readonly) BOOL shown;
- (void)setShown:(BOOL)shown animated:(BOOL)animated;
@end
