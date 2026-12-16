#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Unpacked copies of EPUBs, so chapters can be loaded from real files (with their images, styles
/// and fonts beside them). Throwaway data: it can be deleted at any time and is rebuilt from the
/// book on demand.
@interface RDBookCache : NSObject {
  @private
    NSString *_rootPath;
}

+ (instancetype)cacheAtPath:(NSString *)rootPath;

/// The folder holding the unpacked book `identifier`, unpacking `epubPath` first if needed. A
/// folder only counts once it was completely unpacked, so a crash half way is redone, never
/// trusted. Returns nil and sets `error` if the archive cannot be read or `identifier` is not a
/// plain name.
- (nullable NSString *)directoryForEPUBAtPath:(NSString *)epubPath
                                   identifier:(NSString *)identifier
                                        error:(NSError **)error;

- (void)removeCacheForIdentifier:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
