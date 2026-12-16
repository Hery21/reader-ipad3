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

- (nullable RDEPUBItem *)itemForPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
