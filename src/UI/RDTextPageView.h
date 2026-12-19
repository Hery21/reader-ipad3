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
