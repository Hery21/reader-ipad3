#import "RDAnnotationStore.h"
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

/// Characters (indexes into the chapter's flow) shown as selected; length 0 for none.
@property (nonatomic) NSRange selection;
/// Whether this page holds a bookmark (a ribbon is drawn at the top).
@property (nonatomic) BOOL bookmarked;
/// The selection's colour; nil for the usual blue (the highlighter shows its own colour).
@property (nonatomic, strong) UIColor *selectionColor;
/// The red bookmark ribbon (40 x 60 points), for the readers to show.
+ (UIImage *)ribbonImage;
/// Highlight colour `index` (0...4: yellow, green, blue, pink, orange) as drawn on the page.
+ (UIColor *)highlightColor:(NSUInteger)index;
/// This chapter's highlights; those on this page are drawn behind the text.
@property (nonatomic, copy) NSArray<RDHighlight *> *highlights;

/// Where the margin icon for `notes` (one paragraph's highlights with notes) is, in this view.
- (CGRect)iconRectForNotes:(NSArray<RDHighlight *> *)notes;
/// The character under `point` (in this view), or NSNotFound if `point` is not on this page's
/// text. With `nearest`, the closest character on the page instead, for dragging a selection.
- (NSUInteger)characterIndexAtPoint:(CGPoint)point nearest:(BOOL)nearest;
/// The highlight drawn under `point`, if any.
- (RDHighlight *)highlightAtPoint:(CGPoint)point;
/// The box around the part of `range` on this page, in this view, for placing a menu.
- (CGRect)rectForCharacterRange:(NSRange)range;
/// One rectangle per line the range covers on this page, top to bottom.
- (NSArray<NSValue *> *)lineRectsForCharacterRange:(NSRange)range;
/// The notes behind the margin icon under `point` (several notes in one paragraph share an icon),
/// or nil.
- (NSArray<RDHighlight *> *)notesAtPoint:(CGPoint)point;
/// A highlight's characters in this chapter's flow (repaired by its quote if its offsets drifted).
- (NSRange)rangeOfHighlight:(RDHighlight *)highlight;
/// The box around a highlight on this page, in this view (CGRectNull if it is not on it).
- (CGRect)rectForHighlight:(RDHighlight *)highlight;
@end

/// The back of a page, seen while it curls over: plain paper in the theme's colour. It remembers
/// its front so the reader knows where it is.
@interface RDTextPageBackView : UIView
- (instancetype)initWithFrame:(CGRect)frame front:(RDTextPageView *)front;
@property (nonatomic, readonly) RDTextPageView *front;
@end
