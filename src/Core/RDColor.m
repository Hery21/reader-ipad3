#import "RDColor.h"

@implementation RDColor

+ (BOOL)parseHex:(NSString *)hex rgb:(unsigned *)rgb {
    if (hex.length != 7 || [hex characterAtIndex:0] != '#')
        return NO;
    unsigned value = 0;
    for (NSUInteger i = 1; i < 7; i++) {
        unichar c = [hex characterAtIndex:i];
        unsigned digit;
        if (c >= '0' && c <= '9')
            digit = c - '0';
        else if (c >= 'a' && c <= 'f')
            digit = c - 'a' + 10;
        else if (c >= 'A' && c <= 'F')
            digit = c - 'A' + 10;
        else
            return NO;
        value = value * 16 + digit;
    }
    *rgb = value;
    return YES;
}

+ (unsigned)darken:(unsigned)rgb by:(double)fraction {
    double keep = 1 - (fraction < 0 ? 0 : (fraction > 1 ? 1 : fraction));
    unsigned result = 0;
    for (int shift = 16; shift >= 0; shift -= 8) {
        unsigned channel = (rgb >> shift) & 255;
        result |= (unsigned)(channel * keep + 0.5) << shift;
    }
    return result;
}

@end
