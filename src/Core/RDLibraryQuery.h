#import "RDEPUBPackage.h"
#import "RDLibrary.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RDBookStatus) {
    RDBookStatusNew,      ///< never read
    RDBookStatusReading,  ///< started, not finished
    RDBookStatusFinished, ///< 95% or more
};

typedef NS_ENUM(NSInteger, RDLibraryFilter) {
    RDLibraryFilterAll,
    RDLibraryFilterReading,
    RDLibraryFilterNotStarted,
    RDLibraryFilterFinished,
};

/// What the library screen shows: which books, in what order, the featured one, and the words
/// around them. Pure functions of the books, so they are tested on the host.
@interface RDLibraryQuery : NSObject

+ (RDBookStatus)statusOfBook:(RDBook *)book;

/// The books that match `search` (every word of it in the title or author, ignoring case and
/// accents; nil or blank matches all) and `filter`, in the order `sort` gives.
+ (NSArray<RDBook *> *)booksFrom:(NSArray<RDBook *> *)books
                        matching:(nullable NSString *)search
                          filter:(RDLibraryFilter)filter
                        sortedBy:(RDLibrarySort)sort;

/// Used by RDLibrary too, so the screen and the library never disagree.
+ (NSArray<RDBook *> *)sortedBooks:(NSArray<RDBook *> *)books by:(RDLibrarySort)sort;

/// The book read most recently that is still in progress, or nil.
+ (nullable RDBook *)continueReadingBook:(NSArray<RDBook *> *)books;

/// "Good morning!" (5-11), "Good afternoon!" (12-16), "Good evening!" (otherwise).
+ (NSString *)greetingForHour:(NSInteger)hour;

/// "Today", "Yesterday", "3 days ago", "2 weeks ago", "2 months ago", or "Never opened" for time 0.
/// Calendar days in the zone `secondsFromGMT` east of Greenwich; times are seconds since 1970.
+ (NSString *)relativeDate:(NSTimeInterval)time
                       now:(NSTimeInterval)now
            secondsFromGMT:(NSInteger)secondsFromGMT;

/// "Chapter 2 of 5": `entrySpineIndexes` are the spine positions of the book's top-level contents
/// entries, in order. Nil when there are fewer than two, or the reader is before the first.
+ (nullable NSString *)placeForSpineIndex:(NSUInteger)spineIndex
                        entrySpineIndexes:(NSArray<NSNumber *> *)entrySpineIndexes;
/// The title of the contents entry the reader is in: the last entry, in order, that points at or
/// before `spineIndex` (entries that point nowhere are skipped). Nil if there is none.
+ (nullable NSString *)titleForSpineIndex:(NSUInteger)spineIndex
                                  entries:(nullable NSArray<RDEPUBTOCEntry *> *)entries;
/// "Page 204 of 311" for the 0-based `page`; nil if there are no pages.
+ (nullable NSString *)placeForPage:(NSUInteger)page of:(NSUInteger)count;

/// "7 chapters left", "1 page left", "Last chapter" from a place label ("Chapter 7 of 14", "Page
/// 204 of 311"); nil if the label is nil or is not one of those.
+ (nullable NSString *)remainingForPlace:(nullable NSString *)place;

/// Lines about what the reader has marked: "12 highlights · 3 notes", "2 bookmarks"; nothing for a
/// count of zero (so possibly no lines).
+ (NSArray<NSString *> *)markLinesWithHighlights:(NSUInteger)highlights
                                           notes:(NSUInteger)notes
                                       bookmarks:(NSUInteger)bookmarks;

/// `text` on one line (white space collapsed, trimmed), cut at a word to at most `maxLength`
/// characters and ended with "…" if it was cut. Empty for nil.
+ (NSString *)excerptOfText:(nullable NSString *)text maxLength:(NSUInteger)maxLength;

@end

NS_ASSUME_NONNULL_END
