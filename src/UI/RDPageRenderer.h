#import "RDPageStore.h"
#import <UIKit/UIKit.h>

/// What the renderer needs from the reader it works for.
@protocol RDPageRendererSource <NSObject>
- (NSUInteger)rendererChapterCount;
/// The prepared HTML for a chapter (the same the reader shows) and the folder its files are in.
- (NSString *)rendererHTMLForChapter:(NSUInteger)chapter baseURL:(NSURL **)baseURL;
/// The page configuration (paged layout, margin, size) with this generation number in it.
- (NSDictionary *)rendererPageConfigWithGeneration:(NSInteger)generation;
- (NSString *)rendererKeyForChapter:(NSUInteger)chapter page:(NSInteger)page;
- (UIColor *)rendererBackgroundColor;
- (RDPageStore *)rendererStore;
/// A picture of a page of `chapter` has just been saved.
- (void)rendererDidSavePictureForChapter:(NSUInteger)chapter;
@end

/// Draws the whole book, page by page, in a web view hidden behind the reader's own, and saves a
/// picture of each page, so that by the time the reader turns to a page its picture exists. It
/// starts at the page being read and works outward, skips chapters already finished (even from an
/// earlier session), checks every picture is a finished page before keeping it, and steps aside
/// while the reader is touching the screen.
@interface RDPageRenderer : NSObject <UIWebViewDelegate>
- (instancetype)initWithSource:(id<RDPageRendererSource>)source
                     container:(UIView *)container
                         below:(UIView *)view;
- (void)setFrame:(CGRect)frame;
/// Where the reader is: work starts at this chapter (and page) and spreads outward. Starts work if
/// it was stopped.
- (void)focusOnChapter:(NSUInteger)chapter page:(NSInteger)page;
/// Stop issuing work until `resume...`. The page being drawn is left half done and picked up again.
- (void)pause;
- (void)resumeAfter:(NSTimeInterval)delay;
/// Throw the current work away (the layout changed). Nothing happens until the next
/// `focusOnChapter:page:`.
- (void)stop;
@end
