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

/// What an EPUB says about itself: metadata, reading order, cover and table of contents.
/// All paths are paths inside the zip archive.
@interface RDEPUBPackage : NSObject {
  @private
    NSString *_title;
    NSString *_author;
    NSString *_language;
    NSString *_identifier;
    NSString *_packagePath;
}

+ (nullable RDEPUBPackage *)packageWithArchive:(RDZipArchive *)archive error:(NSError **)error;

@property (nonatomic, readonly, nullable) NSString *title;
/// Several authors are joined with ", ".
@property (nonatomic, readonly, nullable) NSString *author;
@property (nonatomic, readonly, nullable) NSString *language;
@property (nonatomic, readonly, nullable) NSString *identifier;
@property (nonatomic, readonly) NSString *packagePath;

@end

NS_ASSUME_NONNULL_END
