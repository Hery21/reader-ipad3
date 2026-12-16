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

+ (nullable RDLibrary *)libraryAtPath:(NSString *)rootPath error:(NSError **)error;

@property (nonatomic, readonly) NSString *rootPath;
@property (nonatomic, readonly) NSArray<RDBook *> *books;
/// True if library.json was unreadable and has been set aside as library.json.bad; the library then
/// starts empty.
@property (nonatomic, readonly) BOOL wasRecovered;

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
