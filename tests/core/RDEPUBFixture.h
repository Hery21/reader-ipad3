// Test helper: builds small EPUB archives in memory.
#import "RDZipArchive.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface RDEPUBFixture : NSObject
/// An archive with a mimetype, a container.xml pointing at `opfPath`, the OPF and `files` (path ->
/// NSString).
+ (RDZipArchive *)archiveWithOPF:(NSString *)opf
                          atPath:(NSString *)opfPath
                           files:(NSDictionary *)files;
/// An EPUB 2/3 OPF with the given metadata, manifest and spine fragments.
+ (NSString *)opfWithMetadata:(NSString *)metadata
                     manifest:(NSString *)manifest
                        spine:(NSString *)spine;
/// A container.xml pointing at `opfPath`.
+ (NSString *)containerPointingAt:(NSString *)opfPath;
/// The bytes of a small valid EPUB (one chapter). `cover` adds a cover image with those bytes.
+ (NSData *)epubDataWithTitle:(nullable NSString *)title
                       author:(nullable NSString *)author
                        cover:(nullable NSData *)cover;
/// A tiny file that starts like a PDF.
+ (NSData *)pdfData;
@end

NS_ASSUME_NONNULL_END
