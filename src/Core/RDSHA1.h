#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// SHA-1, used to give each book a stable identity (the hash of its file).
/// Written here because Core may only import Foundation, and CommonCrypto is not on the test host.
@interface RDSHA1 : NSObject {
    // Declared here, not in the .m: the host's legacy runtime only allows ivars in the @interface.
  @private
    uint32_t _state[5];
    uint8_t _block[64];
    NSUInteger _blockFill;
    uint64_t _byteCount;
    NSString *_finishedDigest; // set once, from a copy
}

+ (NSString *)hexDigestOfData:(NSData *)data;

/// Streams the file, so a 60 MB book never has to fit in memory. Returns nil and sets `error` on
/// failure.
+ (nullable NSString *)hexDigestOfFileAtPath:(NSString *)path error:(NSError **)error;

- (void)updateWithBytes:(const void *)bytes length:(NSUInteger)length;

/// Finishes the hash. Calling it again returns the same digest; updating afterwards is ignored.
- (NSString *)hexDigest;

@end

NS_ASSUME_NONNULL_END
