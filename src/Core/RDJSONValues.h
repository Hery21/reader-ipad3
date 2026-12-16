#import <Foundation/Foundation.h>
#import <math.h>

// Reading values out of parsed JSON, which can hold anything: check the type before trusting it.

/// A whole, non-negative number that fits in 32 bits (what counts, offsets and indexes are stored
/// as).
static inline BOOL RDJSONCountFromValue(id value, NSUInteger *count) {
    if (![value isKindOfClass:[NSNumber class]])
        return NO;
    double number = [value doubleValue];
    if (number < 0 || number != floor(number) || number > 4294967295.0)
        return NO;
    *count = (NSUInteger)number;
    return YES;
}

static inline BOOL RDJSONReadCount(NSDictionary *dictionary, NSString *key, NSUInteger *count) {
    return RDJSONCountFromValue([dictionary objectForKey:key], count);
}

/// The string under `key`, or nil if it is missing or not a string.
static inline NSString *RDJSONReadString(NSDictionary *dictionary, NSString *key) {
    id string = [dictionary objectForKey:key];
    return [string isKindOfClass:[NSString class]] ? string : nil;
}
