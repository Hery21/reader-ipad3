#import "RDWords.h"

/// Whether the character at `i` belongs to a word: a letter or digit, or an apostrophe or hyphen
/// with word characters on both sides.
static BOOL IsWordCharacter(NSString *string, NSUInteger i) {
    NSCharacterSet *letters = [NSCharacterSet alphanumericCharacterSet];
    unichar c = [string characterAtIndex:i];
    if ([letters characterIsMember:c])
        return YES;
    if (c != '\'' && c != 0x2019 && c != '-')
        return NO;
    return i > 0 && i + 1 < string.length &&
           [letters characterIsMember:[string characterAtIndex:i - 1]] &&
           [letters characterIsMember:[string characterAtIndex:i + 1]];
}

@implementation RDWords

+ (NSRange)wordRangeInString:(NSString *)string atIndex:(NSUInteger)index {
    if (index >= string.length)
        return NSMakeRange(string.length, 0);
    if (!IsWordCharacter(string, index))
        return NSMakeRange(index, 1);
    NSUInteger start = index, end = index + 1;
    while (start > 0 && IsWordCharacter(string, start - 1))
        start--;
    while (end < string.length && IsWordCharacter(string, end))
        end++;
    return NSMakeRange(start, end - start);
}

@end
