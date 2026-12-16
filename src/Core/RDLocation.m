#import "RDLocation.h"
#import <math.h>

static BOOL ReadCount(id value, NSUInteger *count) {
    if (![value isKindOfClass:[NSNumber class]])
        return NO;
    double number = [value doubleValue];
    if (number < 0 || number != floor(number) || number > 4294967295.0)
        return NO;
    *count = (NSUInteger)number;
    return YES;
}

@implementation RDLocation

@synthesize spineIndex = _spineIndex;
@synthesize offset = _offset;

+ (instancetype)locationWithSpineIndex:(NSUInteger)spineIndex offset:(NSUInteger)offset {
    RDLocation *location = [[RDLocation alloc] init];
    location->_spineIndex = spineIndex;
    location->_offset = offset;
    return location;
}

+ (RDLocation *)locationFromDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:[NSDictionary class]])
        return nil;
    NSUInteger spine, offset;
    if (!ReadCount([dictionary objectForKey:@"spine"], &spine) ||
        !ReadCount([dictionary objectForKey:@"offset"], &offset))
        return nil;
    return [self locationWithSpineIndex:spine offset:offset];
}

- (NSDictionary *)dictionaryRepresentation {
    return [NSDictionary
        dictionaryWithObjectsAndKeys:[NSNumber numberWithUnsignedInteger:_spineIndex], @"spine",
                                     [NSNumber numberWithUnsignedInteger:_offset], @"offset", nil];
}

- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[RDLocation class]] && [other spineIndex] == _spineIndex &&
           [other offset] == _offset;
}

- (NSUInteger)hash {
    return _spineIndex * 31 + _offset;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<RDLocation spine %lu offset %lu>",
                                      (unsigned long)_spineIndex, (unsigned long)_offset];
}

@end

@implementation RDBookProgress

- (instancetype)initWithChapterLengths:(NSArray *)lengths {
    if ((self = [super init])) {
        _lengths = [lengths copy];
        for (NSNumber *length in _lengths)
            _total += [length unsignedIntegerValue];
    }
    return self;
}

- (double)fractionAtLocation:(RDLocation *)location {
    if (_total == 0)
        return 0;
    if (location.spineIndex >= _lengths.count)
        return 1;
    NSUInteger before = 0;
    for (NSUInteger i = 0; i < location.spineIndex; i++)
        before += [[_lengths objectAtIndex:i] unsignedIntegerValue];
    NSUInteger length = [[_lengths objectAtIndex:location.spineIndex] unsignedIntegerValue];
    return (double)(before + MIN(location.offset, length)) / (double)_total;
}

- (RDLocation *)locationAtFraction:(double)fraction {
    if (_total == 0)
        return [RDLocation locationWithSpineIndex:0 offset:0];
    // Clamped (and NaN sent to 0) so the conversion below is always defined; out-of-range llround
    // is undefined.
    double clamped = !(fraction > 0) ? 0 : (fraction > 1 ? 1 : fraction); // also catches NaN
    NSUInteger target = (NSUInteger)llround(clamped * (double)_total);
    NSUInteger start = 0, lastWithText = 0, lastLength = 0;
    for (NSUInteger i = 0; i < _lengths.count; i++) {
        NSUInteger length = [[_lengths objectAtIndex:i] unsignedIntegerValue];
        if (length == 0)
            continue;
        if (target < start + length)
            return [RDLocation locationWithSpineIndex:i offset:target - start];
        lastWithText = i;
        lastLength = length;
        start += length;
    }
    return [RDLocation locationWithSpineIndex:lastWithText offset:lastLength];
}

@end
