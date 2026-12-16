#import "RDZipArchive.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RDEPUBErrorDomain;

typedef NS_ENUM(NSInteger, RDEPUBError) {
    RDEPUBErrorNotAnEPUB = 1,  ///< no META-INF/container.xml
    RDEPUBErrorMissingPackage, ///< the container points at a package file that is not in the
                               ///< archive
    RDEPUBErrorInvalidPackage, ///< the package file is unreadable or has no usable spine
};

/// The archive path that `href` names when found in the file at `basePath`, or nil if it is empty,
/// external (has a scheme), or climbs out of the archive. Percent escapes are decoded and any
/// `#fragment` or `?query` is dropped; a leading "/" means the archive root.
FOUNDATION_EXPORT NSString *_Nullable RDEPUBResolvePath(NSString *basePath, NSString *href);

/// The part of `href` after "#", or nil if there is none.
FOUNDATION_EXPORT NSString *_Nullable RDEPUBFragmentOfHref(NSString *href);

/// A file the package lists in its manifest.
@interface RDEPUBItem : NSObject {
  @private
    NSString *_identifier;
    NSString *_path;
    NSString *_mediaType;
    NSArray *_properties;
    BOOL _linear;
}
- (instancetype)initWithIdentifier:(NSString *)identifier
                              path:(NSString *)path
                         mediaType:(NSString *)mediaType
                        properties:(NSArray<NSString *> *)properties
                            linear:(BOOL)linear;
@property (nonatomic, readonly) NSString *identifier;
/// Where the file is in the archive.
@property (nonatomic, readonly) NSString *path;
@property (nonatomic, readonly) NSString *mediaType;
/// The manifest `properties` attribute split on spaces, such as "nav", "cover-image", "scripted".
@property (nonatomic, readonly) NSArray<NSString *> *properties;
/// False for a spine entry marked linear="no" (notes, answers); true otherwise.
@property (nonatomic, readonly) BOOL linear;
@end

/// One line of the table of contents.
@interface RDEPUBTOCEntry : NSObject {
  @private
    NSString *_title;
    NSString *_path;
    NSString *_fragment;
    NSUInteger _level;
    NSUInteger _spineIndex;
}
- (instancetype)initWithTitle:(NSString *)title
                         path:(nullable NSString *)path
                     fragment:(nullable NSString *)fragment
                        level:(NSUInteger)level
                   spineIndex:(NSUInteger)spineIndex;
@property (nonatomic, readonly) NSString *title;
/// The archive path it points at, or nil for a heading with no link (or a link that cannot be
/// followed).
@property (nonatomic, readonly, nullable) NSString *path;
/// The `#fragment` of the link, if any.
@property (nonatomic, readonly, nullable) NSString *fragment;
/// Nesting depth, 0 for top level.
@property (nonatomic, readonly) NSUInteger level;
/// Index of the target in the spine, or NSNotFound.
@property (nonatomic, readonly) NSUInteger spineIndex;
@end

/// What an EPUB says about itself: metadata, reading order, cover and table of contents.
/// All paths are paths inside the zip archive.
@interface RDEPUBPackage : NSObject {
  @private
    NSString *_title;
    NSString *_author;
    NSString *_language;
    NSString *_identifier;
    NSString *_packagePath;
    NSArray *_manifest;
    NSArray *_spine;
    NSDictionary *_itemsByPath;
    NSString *_coverPath;
    NSArray *_toc;
}

+ (nullable RDEPUBPackage *)packageWithArchive:(RDZipArchive *)archive error:(NSError **)error;

@property (nonatomic, readonly, nullable) NSString *title;
/// Several authors are joined with ", ".
@property (nonatomic, readonly, nullable) NSString *author;
@property (nonatomic, readonly, nullable) NSString *language;
@property (nonatomic, readonly, nullable) NSString *identifier;
@property (nonatomic, readonly) NSString *packagePath;
/// Every listed file that exists in the archive.
@property (nonatomic, readonly) NSArray<RDEPUBItem *> *manifest;
/// The reading order: spine entries whose file is listed and present, in spine order. Never empty.
@property (nonatomic, readonly) NSArray<RDEPUBItem *> *spine;

/// The cover image's archive path, if the book names one.
@property (nonatomic, readonly, nullable) NSString *coverPath;
/// The table of contents in reading order, nested entries following their parent. Empty if the book
/// has none.
@property (nonatomic, readonly) NSArray<RDEPUBTOCEntry *> *toc;

- (nullable RDEPUBItem *)itemForPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
