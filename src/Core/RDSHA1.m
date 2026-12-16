#import "RDSHA1.h"

static uint32_t RotateLeft(uint32_t value, int bits) {
    return (value << bits) | (value >> (32 - bits));
}

static void ProcessBlock(uint32_t state[5], const uint8_t *block) {
    uint32_t w[80];
    for (int i = 0; i < 16; i++) {
        w[i] = ((uint32_t)block[4 * i] << 24) | ((uint32_t)block[4 * i + 1] << 16) |
               ((uint32_t)block[4 * i + 2] << 8) | (uint32_t)block[4 * i + 3];
    }
    for (int i = 16; i < 80; i++)
        w[i] = RotateLeft(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);

    uint32_t a = state[0], b = state[1], c = state[2], d = state[3], e = state[4];
    for (int i = 0; i < 80; i++) {
        uint32_t f, k;
        if (i < 20) {
            f = (b & c) | (~b & d);
            k = 0x5A827999;
        } else if (i < 40) {
            f = b ^ c ^ d;
            k = 0x6ED9EBA1;
        } else if (i < 60) {
            f = (b & c) | (b & d) | (c & d);
            k = 0x8F1BBCDC;
        } else {
            f = b ^ c ^ d;
            k = 0xCA62C1D6;
        }
        uint32_t temp = RotateLeft(a, 5) + f + e + k + w[i];
        e = d;
        d = c;
        c = RotateLeft(b, 30);
        b = a;
        a = temp;
    }
    state[0] += a;
    state[1] += b;
    state[2] += c;
    state[3] += d;
    state[4] += e;
}

@implementation RDSHA1

- (instancetype)init {
    if ((self = [super init])) {
        _state[0] = 0x67452301;
        _state[1] = 0xEFCDAB89;
        _state[2] = 0x98BADCFE;
        _state[3] = 0x10325476;
        _state[4] = 0xC3D2E1F0;
    }
    return self;
}

- (void)updateWithBytes:(const void *)bytes length:(NSUInteger)length {
    if (_finishedDigest)
        return;
    const uint8_t *p = bytes;
    _byteCount += length;
    while (length > 0) {
        NSUInteger take = MIN(length, 64 - _blockFill);
        memcpy(_block + _blockFill, p, take);
        _blockFill += take;
        p += take;
        length -= take;
        if (_blockFill == 64) {
            ProcessBlock(_state, _block);
            _blockFill = 0;
        }
    }
}

- (NSString *)hexDigest {
    if (_finishedDigest)
        return _finishedDigest;
    uint64_t bitCount = _byteCount * 8;
    uint8_t pad = 0x80;
    [self updateWithBytes:&pad length:1];
    uint8_t zero = 0;
    while (_blockFill != 56)
        [self updateWithBytes:&zero length:1];
    uint8_t length[8];
    for (int i = 0; i < 8; i++)
        length[i] = (uint8_t)(bitCount >> (56 - 8 * i));
    [self updateWithBytes:length length:8];

    NSMutableString *hex = [NSMutableString stringWithCapacity:40];
    for (int i = 0; i < 5; i++)
        [hex appendFormat:@"%08x", _state[i]];
    _finishedDigest = [hex copy];
    return _finishedDigest;
}

+ (NSString *)hexDigestOfData:(NSData *)data {
    RDSHA1 *sha = [[RDSHA1 alloc] init];
    [sha updateWithBytes:data.bytes length:data.length];
    return [sha hexDigest];
}

+ (NSString *)hexDigestOfFileAtPath:(NSString *)path error:(NSError **)error {
    FILE *file = fopen(path.fileSystemRepresentation, "rb");
    if (!file) {
        if (error)
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain
                                         code:errno
                                     userInfo:@{NSFilePathErrorKey : path}];
        return nil;
    }
    RDSHA1 *sha = [[RDSHA1 alloc] init];
    uint8_t buffer[65536];
    size_t count;
    while ((count = fread(buffer, 1, sizeof buffer, file)) > 0)
        [sha updateWithBytes:buffer length:count];
    BOOL failed = ferror(file) != 0;
    int savedErrno = errno;
    fclose(file);
    if (failed) {
        if (error)
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain
                                         code:savedErrno
                                     userInfo:@{NSFilePathErrorKey : path}];
        return nil;
    }
    return [sha hexDigest];
}

@end
