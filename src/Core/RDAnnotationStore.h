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

/// A saved place, with an optional label. For a PDF the location is (page index, 0).
@interface RDBookmark : NSObject {
  @private
    NSString *_identifier;
    RDLocation *_location;
    NSString *_label;
    NSTimeInterval _created;
}
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) RDLocation *location;
@property (nonatomic, readonly, nullable) NSString *label;
@property (nonatomic, readonly) NSTimeInterval created;
@end

/// A note pinned to a point on a PDF page. x and y run 0...1 across the page, so the pin keeps its
/// place at any zoom.
@interface RDPin : NSObject {
  @private
    NSString *_identifier;
    NSUInteger _page;
    double _x;
    double _y;
    NSString *_text;
    NSTimeInterval _created;
}
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) NSUInteger page;
@property (nonatomic, readonly) double x;
@property (nonatomic, readonly) double y;
@property (nonatomic, readonly) NSString *text;
@property (nonatomic, readonly) NSTimeInterval created;
@end

/// Everything the reader remembers about one book: highlights and notes, bookmarks, PDF pins and
/// the reading position. Plain data in, plain JSON out.
@interface RDAnnotationStore : NSObject {
  @private
    NSMutableArray *_highlights;
    NSMutableArray *_bookmarks;
    NSMutableArray *_pins;
    RDLocation *_position;
    NSString *_path;
    BOOL _wasRecovered;
    NSDictionary *_savedForm; // what is on disk (or was loaded), to tell whether anything changed
}

/// A store with nothing in it and nowhere to save.
+ (instancetype)emptyStore;

/// Reads the form written by -dictionaryRepresentation. Fails with
/// RDAnnotationErrorUnsupportedVersion for a newer version and RDAnnotationErrorCorrupt for
/// anything malformed.
+ (nullable RDAnnotationStore *)storeFromDictionary:(NSDictionary *)dictionary
                                              error:(NSError **)error;

- (NSDictionary *)dictionaryRepresentation;

/// Loads the store kept in the JSON file at `path`.
/// - No file yet: an empty store that will save to `path` (nothing is written until -save:).
/// - A file that is not a valid annotations file: it is moved to `path` + ".bad" (replacing an
/// older copy),
///   and the store starts empty with `wasRecovered` set. The original bytes are never overwritten.
/// - A file written by a newer app: nil with RDAnnotationErrorUnsupportedVersion, and the file is
/// left untouched.
+ (nullable RDAnnotationStore *)storeAtPath:(NSString *)path error:(NSError **)error;

/// Where -save: writes, or nil for a store made with +emptyStore.
@property (nonatomic, readonly, nullable) NSString *path;
/// True if the file at `path` was corrupt and has been set aside as ".bad".
@property (nonatomic, readonly) BOOL wasRecovered;
@property (nonatomic, readonly) BOOL hasUnsavedChanges;

/// Writes the file atomically (creating folders as needed). Does nothing if nothing changed. On
/// failure the changes stay unsaved.
- (BOOL)save:(NSError **)error;

/// In reading order (chapter, then start).
@property (nonatomic, readonly) NSArray<RDHighlight *> *highlights;
/// In reading order.
@property (nonatomic, readonly) NSArray<RDBookmark *> *bookmarks;
/// By page, then top to bottom.
@property (nonatomic, readonly) NSArray<RDPin *> *pins;
/// Highlights (and notes) and bookmarks together, in reading order; a bookmark comes before a
/// highlight starting at the same place.
@property (nonatomic, readonly) NSArray *annotationsInReadingOrder;
/// For a PDF: bookmarks and pins together by page; on a page its bookmark first, then its pins top
/// to bottom.
@property (nonatomic, readonly) NSArray *pdfMarksInPageOrder;
/// Where the reader last was, or nil if never opened.
@property (nonatomic, retain, nullable) RDLocation *position;

/// Returns nil if the range is empty or backwards, or the colour index is out of range.
- (nullable RDHighlight *)addHighlightInSpine:(NSUInteger)spineIndex
                                        start:(NSUInteger)start
                                          end:(NSUInteger)end
                                        quote:(NSString *)quote
                                   colorIndex:(NSUInteger)colorIndex;
- (BOOL)removeHighlightWithIdentifier:(NSString *)identifier;
/// Return the updated highlight, or nil if there is no such highlight (or the colour is out of
/// range).
- (nullable RDHighlight *)setColorIndex:(NSUInteger)colorIndex
             forHighlightWithIdentifier:(NSString *)identifier;
/// A nil, empty or whitespace-only note removes the note.
- (nullable RDHighlight *)setNote:(nullable NSString *)note
       forHighlightWithIdentifier:(NSString *)identifier;
- (NSArray<RDHighlight *> *)highlightsInSpine:(NSUInteger)spineIndex;

- (RDBookmark *)addBookmarkAtLocation:(RDLocation *)location label:(nullable NSString *)label;
/// The bookmarks in chapter `spineIndex` at offsets from `start` up to (not including) `end`: the
/// ones on a page that shows that stretch of text.
- (NSArray<RDBookmark *> *)bookmarksInSpine:(NSUInteger)spineIndex
                                       from:(NSUInteger)start
                                         to:(NSUInteger)end;
- (BOOL)removeBookmarkWithIdentifier:(NSString *)identifier;
/// A nil, empty or whitespace-only label removes the label.
- (nullable RDBookmark *)setLabel:(nullable NSString *)label
        forBookmarkWithIdentifier:(NSString *)identifier;

/// Returns nil if x or y is outside 0...1 (or not a number).
- (nullable RDPin *)addPinOnPage:(NSUInteger)page x:(double)x y:(double)y text:(NSString *)text;
- (BOOL)removePinWithIdentifier:(NSString *)identifier;
- (nullable RDPin *)setText:(NSString *)text forPinWithIdentifier:(NSString *)identifier;
- (NSArray<RDPin *> *)pinsOnPage:(NSUInteger)page;

@end

NS_ASSUME_NONNULL_END
