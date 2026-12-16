#import "RDLocation.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RDAnnotationErrorDomain;

typedef NS_ENUM(NSInteger, RDAnnotationError) {
    RDAnnotationErrorUnsupportedVersion =
        1, ///< written by a newer version of the app; the file is left untouched
    RDAnnotationErrorCorrupt,
    RDAnnotationErrorIO,
};

/// How many highlight colours there are; a highlight's colourIndex is below this.
extern const NSUInteger RDHighlightColorCount;

/// A highlighted passage of an EPUB chapter, optionally with a note. It anchors to text offsets,
/// never to a page. Immutable: the store replaces it when it changes.
@interface RDHighlight : NSObject {
  @private
    NSString *_identifier;
    NSUInteger _spineIndex;
    NSUInteger _start;
    NSUInteger _end;
    NSString *_quote;
    NSUInteger _colorIndex;
    NSString *_note;
    NSTimeInterval _created;
}
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) NSUInteger spineIndex;
/// Text offsets within the chapter, start < end.
@property (nonatomic, readonly) NSUInteger start;
@property (nonatomic, readonly) NSUInteger end;
/// The highlighted text, kept so the range can be checked and repaired if the offsets drift.
@property (nonatomic, readonly) NSString *quote;
@property (nonatomic, readonly) NSUInteger colorIndex;
@property (nonatomic, readonly, nullable) NSString *note;
/// Seconds since 1970.
@property (nonatomic, readonly) NSTimeInterval created;
@end

/// Everything the reader remembers about one book: highlights and notes, bookmarks, PDF pins and
/// the reading position. Plain data in, plain JSON out.
@interface RDAnnotationStore : NSObject {
  @private
    NSMutableArray *_highlights;
    NSArray *_bookmarks;
    NSArray *_pins;
    RDLocation *_position;
}

/// A store with nothing in it and nowhere to save.
+ (instancetype)emptyStore;

/// Reads the form written by -dictionaryRepresentation. Fails with
/// RDAnnotationErrorUnsupportedVersion for a newer version and RDAnnotationErrorCorrupt for
/// anything malformed.
+ (nullable RDAnnotationStore *)storeFromDictionary:(NSDictionary *)dictionary
                                              error:(NSError **)error;

- (NSDictionary *)dictionaryRepresentation;

/// In reading order (chapter, then start).
@property (nonatomic, readonly) NSArray<RDHighlight *> *highlights;
@property (nonatomic, readonly) NSArray *bookmarks;
@property (nonatomic, readonly) NSArray *pins;
/// Where the reader last was, or nil if never opened.
@property (nonatomic, readonly, nullable) RDLocation *position;

/// Returns nil if the range is empty or backwards, or the colour index is out of range.
- (nullable RDHighlight *)addHighlightInSpine:(NSUInteger)spineIndex
                                        start:(NSUInteger)start
                                          end:(NSUInteger)end
                                        quote:(NSString *)quote
                                   colorIndex:(NSUInteger)colorIndex;
- (BOOL)removeHighlightWithIdentifier:(NSString *)identifier;
- (NSArray<RDHighlight *> *)highlightsInSpine:(NSUInteger)spineIndex;

@end

NS_ASSUME_NONNULL_END
