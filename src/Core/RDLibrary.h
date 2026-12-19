#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RDLibraryErrorDomain;

typedef NS_ENUM(NSInteger, RDLibraryError) {
    RDLibraryErrorUnsupportedFormat = 1, ///< not an .epub or .pdf
    RDLibraryErrorInvalidBook,           ///< has the extension but is not a readable book
    RDLibraryErrorIO,
    RDLibraryErrorUnsupportedVersion, ///< library.json was written by a newer app; it is left
                                      ///< untouched
};

typedef NS_ENUM(NSInteger, RDBookFormat) {
    RDBookFormatEPUB = 0,
    RDBookFormatPDF = 1,
};

typedef NS_ENUM(NSInteger, RDLibrarySort) {
    RDLibrarySortLastRead,  ///< books read recently first, then unread ones, newest added first
    RDLibrarySortTitle,     ///< A to Z, ignoring case
    RDLibrarySortDateAdded, ///< newest first
    RDLibrarySortTitleDescending,
    RDLibrarySortAuthor,   ///< A to Z; books without an author last
    RDLibrarySortProgress, ///< furthest first
};

/// One book in the library. Immutable: the library replaces it when it changes.
@interface RDBook : NSObject {
  @private
    NSString *_identifier;
    NSString *_title;
    NSString *_author;
    RDBookFormat _format;
    NSTimeInterval _added;
    NSTimeInterval _lastRead;
    double _progress;
    NSString *_place;
}
/// The SHA-1 of the book file, so the same book is always the same book, whatever it is called.
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly, nullable) NSString *author;
@property (nonatomic, readonly) RDBookFormat format;
/// Seconds since 1970.
@property (nonatomic, readonly) NSTimeInterval added;
/// Seconds since 1970, or 0 if the book was never opened.
@property (nonatomic, readonly) NSTimeInterval lastRead;
/// 0...1 through the book.
@property (nonatomic, readonly) double progress;
/// Where the reader was, in words ("Chapter 7 of 14", "Page 204 of 311"), or nil if not recorded.
@property (nonatomic, readonly, nullable) NSString *place;
@end

/// The books the app knows about, kept in a folder:
///   library.json   the list
///   Books/<id>.epub|pdf   the files (copies; originals are never touched)
///   Covers/<id>.<ext>      cover images
///   Annotations/<id>.json  notes and highlights (see RDAnnotationStore)
@interface RDLibrary : NSObject {
  @private
    NSString *_rootPath;
    NSMutableArray *_books;
    BOOL _wasRecovered;
}

/// Opens the library kept in `rootPath`.
/// - No library.json yet: an empty library (nothing is written until something is added).
/// - A library.json that is unreadable as a library: set aside as library.json.bad, an empty
/// library, and
///   `wasRecovered` is set. Books stay in Books/; add them again and their notes reattach (same
///   SHA-1).
/// - A library.json from a newer app: nil with RDLibraryErrorUnsupportedVersion; the file is left
/// untouched.
/// - Something unreadable at that path (a folder): nil with RDLibraryErrorIO.
+ (nullable RDLibrary *)libraryAtPath:(NSString *)rootPath error:(NSError **)error;

@property (nonatomic, readonly) NSString *rootPath;
@property (nonatomic, readonly) NSArray<RDBook *> *books;
/// True if library.json was unreadable and has been set aside as library.json.bad; the library then
/// starts empty.
@property (nonatomic, readonly) BOOL wasRecovered;

- (NSArray<RDBook *> *)booksSortedBy:(RDLibrarySort)sort;

/// Notes that the book was read: `progress` (clamped to 0...1, NaN keeps the old value) and the
/// time. Returns the updated book, or nil if the book is not in this library. Changes the list in
/// memory; call -save: to keep them.
- (nullable RDBook *)recordReadingOfBook:(RDBook *)book
                                progress:(double)progress
                                      at:(NSTimeInterval)time;
/// The same, and records `place` (nil leaves the recorded place as it is).
- (nullable RDBook *)recordReadingOfBook:(RDBook *)book
                                progress:(double)progress
                                   place:(nullable NSString *)place
                                      at:(NSTimeInterval)time;

/// Writes library.json (atomically).
- (BOOL)save:(NSError **)error;

/// Removes the book from the list, then deletes its file and cover, and its annotations if asked.
/// If the list cannot be saved nothing is removed.
- (BOOL)deleteBook:(RDBook *)book
    deletingAnnotations:(BOOL)deleteAnnotations
                  error:(NSError **)error;

/// Copies the .epub or .pdf into the library and returns its book. A book that is already there
/// (same contents) is returned as it is, with `isNew` NO. On any failure nothing is left behind.
- (nullable RDBook *)importBookAtPath:(NSString *)path
                                isNew:(nullable BOOL *)isNew
                                error:(NSError **)error;

- (NSString *)filePathForBook:(RDBook *)book;
- (BOOL)isFilePresentForBook:(RDBook *)book;
/// The saved cover image, or nil if the book has none.
- (nullable NSString *)coverPathForBook:(RDBook *)book;
- (NSString *)annotationsPathForBook:(RDBook *)book;

@end

NS_ASSUME_NONNULL_END
