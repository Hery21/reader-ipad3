#import "RDReaderSettings.h"
#import "RDTextFlow.h"
#import <UIKit/UIKit.h>

/// One chapter laid out in pages with TextKit: one text container per page, all sharing one layout
/// manager. Built in full when made, so it can be made on a background queue and then only drawn
/// from the main thread.
@interface RDTextChapter : NSObject

/// `textSize` is the area text may use on a page (the screen minus the margins). Images are read
/// relative to `chapterPath` (the chapter's file).
- (instancetype)initWithFlow:(RDTextFlow *)flow
                    settings:(RDReaderSettings *)settings
                    textSize:(CGSize)textSize
                 chapterPath:(NSString *)chapterPath;

@property (nonatomic, readonly) RDTextFlow *flow;
@property (nonatomic, readonly) CGSize textSize;
@property (nonatomic, readonly) NSUInteger pageCount; // at least 1
@property (nonatomic, readonly) NSLayoutManager *layoutManager;
@property (nonatomic, readonly) UIColor *backgroundColor;

- (NSTextContainer *)containerForPage:(NSUInteger)page;
/// The characters (indexes into flow.string) shown on `page`.
- (NSRange)characterRangeOfPage:(NSUInteger)page;
/// The page showing character `index`; past the end means the last page.
- (NSUInteger)pageForCharacterIndex:(NSUInteger)index;

@end
