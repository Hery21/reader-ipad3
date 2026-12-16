#import "RDSHA1.h"
#import "RDTest.h"

RDTest(sha1OfEmptyData) {
    RDAssertEqualObjects(@"da39a3ee5e6b4b0d3255bfef95601890afd80709",
                         [RDSHA1 hexDigestOfData:[NSData data]]);
}

RDTest(sha1OfAbc) {
    NSData *data = [@"abc" dataUsingEncoding:NSUTF8StringEncoding];
    RDAssertEqualObjects(@"a9993e364706816aba3e25717850c26c9cd0d89d",
                         [RDSHA1 hexDigestOfData:data]);
}

RDTest(sha1OfTwoBlockMessage) {
    NSData *data = [@"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        dataUsingEncoding:NSUTF8StringEncoding];
    RDAssertEqualObjects(@"84983e441c3bd26ebaae4aa1f95129e5e54670f1",
                         [RDSHA1 hexDigestOfData:data]);
}

RDTest(sha1OfOneMillionAs) {
    NSMutableData *data = [NSMutableData dataWithLength:1000000];
    memset(data.mutableBytes, 'a', data.length);
    RDAssertEqualObjects(@"34aa973cd4c4daa4f61eeb2bdbad27316534016f",
                         [RDSHA1 hexDigestOfData:data]);
}

RDTest(sha1IsTheSameWhenFedInUnevenChunks) {
    NSMutableData *data = [NSMutableData dataWithLength:1000];
    for (NSUInteger i = 0; i < data.length; i++)
        ((uint8_t *)data.mutableBytes)[i] = (uint8_t)(i * 7);
    RDSHA1 *chunked = [[RDSHA1 alloc] init];
    NSUInteger sizes[] = {1, 63, 64, 65, 3, 800, 4};
    NSUInteger offset = 0;
    for (int i = 0; i < 7; i++) {
        [chunked updateWithBytes:(const uint8_t *)data.bytes + offset length:sizes[i]];
        offset += sizes[i];
    }
    RDAssertEqualInt(1000, offset);
    RDAssertEqualObjects([RDSHA1 hexDigestOfData:data], [chunked hexDigest]);
}

RDTest(sha1OfAFileMatchesTheDataDigest) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"rd-sha1-test.bin"];
    NSMutableData *data = [NSMutableData dataWithLength:200000]; // several read chunks
    for (NSUInteger i = 0; i < data.length; i++)
        ((uint8_t *)data.mutableBytes)[i] = (uint8_t)(i % 251);
    RDAssertTrue([data writeToFile:path atomically:YES]);
    NSError *error = nil;
    RDAssertEqualObjects([RDSHA1 hexDigestOfData:data], [RDSHA1 hexDigestOfFileAtPath:path
                                                                                error:&error]);
    RDAssertTrue(error == nil);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

RDTest(sha1OfAMissingFileFailsWithAnError) {
    NSError *error = nil;
    NSString *digest = [RDSHA1 hexDigestOfFileAtPath:@"/nonexistent/rd-no-such-file" error:&error];
    RDAssertTrue(digest == nil);
    RDAssertTrue(error != nil);
}
