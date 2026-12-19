#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Inline looks a run of text can have, combined.
typedef NS_OPTIONS(NSUInteger, RDTextTraits) {
    RDTextTraitBold = 1 << 0,
    RDTextTraitItalic = 1 << 1,
    RDTextTraitMonospace = 1 << 2,
    RDTextTraitUnderline = 1 << 3,
    RDTextTraitStrike = 1 << 4,
    RDTextTraitSuperscript = 1 << 5,
    RDTextTraitSubscript = 1 << 6,
};

/// What kind of paragraph a run is in.
typedef NS_ENUM(NSUInteger, RDTextBlock) {
    RDTextBlockParagraph,
    RDTextBlockHeading, // see headingLevel
    RDTextBlockListItem,
    RDTextBlockPreformatted, // whitespace kept
    RDTextBlockCentered,
};

/// A stretch of the flow's string that looks the same throughout.
@interface RDTextRun : NSObject {
  @private
    NSRange _range;
    RDTextTraits _traits;
    RDTextBlock _block;
    NSUInteger _headingLevel;
    NSUInteger _indent;
    NSString *_href;
    NSString *_imageSource;
}
@property (nonatomic, assign) NSRange range;
@property (nonatomic, assign) RDTextTraits traits;
@property (nonatomic, assign) RDTextBlock block;
/// 1...6 for a heading, else 0.
@property (nonatomic, assign) NSUInteger headingLevel;
/// How many quotes and lists the run sits inside.
@property (nonatomic, assign) NSUInteger indent;
/// The link target, as written in the book.
@property (nonatomic, copy, nullable) NSString *href;
/// For an image (one U+FFFC character): its src, as written in the book.
@property (nonatomic, copy, nullable) NSString *imageSource;
- (BOOL)hasSameLookAs:(RDTextRun *)other;
@end

/// A chapter as text to lay out natively: one string, with paragraphs separated by "\n", and the
/// runs that say how each part looks. Whitespace is collapsed the way a browser does it, so the
/// string differs from the chapter's raw text; the flow maps between its own indexes and source
/// offsets (the offsets web/anchor.js and RDLocation use: every character of every text node in the
/// body, whitespace included), so saved positions keep working.
///
/// The book's own CSS is ignored: looks come from the elements alone.
/// shortcut: no CSS (classes that bold, centre or hide text are lost), upgrade if real books need
/// it.
@interface RDTextFlow : NSObject {
  @private
    NSString *_string;
    NSArray *_runs;
    NSDictionary *_anchors;
    NSData *_segments;
    NSUInteger _sourceLength;
}

/// Never nil. A chapter that is not well-formed XML becomes its text with the tags removed.
+ (RDTextFlow *)flowWithChapterData:(NSData *)data;

@property (nonatomic, readonly) NSString *string;
/// In order, covering the whole string, neighbours never alike.
@property (nonatomic, readonly) NSArray<RDTextRun *> *runs;
/// Element id -> index in the string where that element starts (for links and the contents).
@property (nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *anchors;

/// The source offset of the character at `index`. A character the flow added (a paragraph break, a
/// list bullet) maps to the source offset where the following text starts.
- (NSUInteger)sourceOffsetAtIndex:(NSUInteger)index;
/// The index showing source offset `offset`. Whitespace that was collapsed away maps to the next
/// character shown; an offset past the end maps to the end of the string.
- (NSUInteger)indexAtSourceOffset:(NSUInteger)offset;

/// The word around `index` (letters and digits, with an apostrophe or hyphen inside a word kept),
/// or just that character if it is not part of a word. Past the end: an empty range at the end.
- (NSRange)wordRangeAtIndex:(NSUInteger)index;

/// Where the paragraph holding `index` starts (paragraphs end at "\n"; a line break inside one does
/// not count). Past the end: the start of the last paragraph.
- (NSUInteger)paragraphStartAtIndex:(NSUInteger)index;

/// Where a highlight saved as source offsets `start`...`end` with text `quote` is now. If the text
/// there is not the quote (the offsets drifted), the copy of the quote nearest the old place;
/// failing that (or with no quote), the old offsets as they are.
- (NSRange)rangeOfHighlightFrom:(NSUInteger)start to:(NSUInteger)end quote:(NSString *)quote;

@end

NS_ASSUME_NONNULL_END
