#import "RDTextChapter.h"
#import <UIKit/UIKit.h>

/// Draws one page of a laid-out chapter, with a small line of text (the progress) at the bottom.
@interface RDTextPageView : UIView
- (instancetype)initWithFrame:(CGRect)frame
                      chapter:(RDTextChapter *)chapter
                 chapterIndex:(NSUInteger)chapterIndex
                         page:(NSUInteger)page
                   textOrigin:(CGPoint)textOrigin
                       footer:(NSString *)footer
                  footerColor:(UIColor *)footerColor;
@property (nonatomic, readonly) RDTextChapter *chapter;
@property (nonatomic, readonly) NSUInteger chapterIndex;
@property (nonatomic, readonly) NSUInteger page;
@end

/// The back of a page, seen while it curls over: plain paper in the theme's colour. It remembers
/// its front so the reader knows where it is.
@interface RDTextPageBackView : UIView
- (instancetype)initWithFrame:(CGRect)frame front:(RDTextPageView *)front;
@property (nonatomic, readonly) RDTextPageView *front;
@end
