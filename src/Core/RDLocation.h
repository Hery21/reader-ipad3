#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A place in a book: which spine item (chapter file) and which character in its text.
/// Stored as a text offset, not a page, so it survives font changes and rotation.
@interface RDLocation : NSObject {
  @private
    NSUInteger _spineIndex;
    NSUInteger _offset;
}

+ (instancetype)locationWithSpineIndex:(NSUInteger)spineIndex offset:(NSUInteger)offset;

/// Reads the form written by -dictionaryRepresentation. Returns nil for anything else: missing
/// keys, non-numbers, negative or fractional values. Extra keys are ignored.
+ (nullable RDLocation *)locationFromDictionary:(NSDictionary *)dictionary;

/// @{ @"spine": n, @"offset": k }, plain JSON.
- (NSDictionary *)dictionaryRepresentation;

@property (nonatomic, readonly) NSUInteger spineIndex;
@property (nonatomic, readonly) NSUInteger offset;

@end

/// Turns locations into "how far through the book" and back, from the text length of each chapter.
@interface RDBookProgress : NSObject {
  @private
    NSArray *_lengths;
    NSUInteger _total;
}

/// `lengths` holds one NSNumber per spine item: the number of characters in its text.
- (instancetype)initWithChapterLengths:(NSArray<NSNumber *> *)lengths;

/// 0...1. An offset past the end of its chapter counts as the chapter's end, and a chapter past the
/// end of the book as the end of the book. A book with no text is always 0.
- (double)fractionAtLocation:(RDLocation *)location;

/// The location at `fraction` (clamped to 0...1). A fraction exactly on a chapter boundary lands at
/// the start of the following chapter; 1 is the end of the last chapter that has text.
- (RDLocation *)locationAtFraction:(double)fraction;

@end

NS_ASSUME_NONNULL_END
