#import <Foundation/Foundation.h>

/// The chapters a continuous scroll holds, in order, numbered as one run of equal-height rows (one
/// row per page). Chapters are added and dropped at either end as the reader scrolls.
@interface RDScrollStrip : NSObject {
  @private
    NSUInteger _firstChapter;
    NSMutableArray *_pageCounts;
}
- (instancetype)initWithChapter:(NSUInteger)chapter pageCount:(NSUInteger)pageCount;
- (void)prependChapterWithPageCount:(NSUInteger)pageCount;
- (void)appendChapterWithPageCount:(NSUInteger)pageCount;
/// Each returns the dropped chapter's page count, or 0 (and drops nothing) if one chapter is left.
- (NSUInteger)dropFirstChapter;
- (NSUInteger)dropLastChapter;

@property (nonatomic, readonly) NSUInteger firstChapter;
@property (nonatomic, readonly) NSUInteger lastChapter;
@property (nonatomic, readonly) NSUInteger chapterCount;
@property (nonatomic, readonly) NSUInteger rowCount;

/// NSNotFound if that page is not in the strip.
- (NSUInteger)rowOfChapter:(NSUInteger)chapter page:(NSUInteger)page;
/// NO if `row` is past the end.
- (BOOL)getChapter:(NSUInteger *)chapter page:(NSUInteger *)page atRow:(NSUInteger)row;
@end
