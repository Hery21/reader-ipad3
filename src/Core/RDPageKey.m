#import "RDPageKey.h"

const NSInteger RDPageLast = -1;
const NSInteger RDPageDone = -2;

/// Only letters, digits, "_", "-" and "." survive, and ".." cannot appear: a name can never climb
/// out of its folder.
static NSString *PlainName(NSString *name) {
    NSMutableString *plain = [NSMutableString string];
    NSCharacterSet *allowed =
        [NSCharacterSet characterSetWithCharactersInString:
                            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-."];
    for (NSUInteger i = 0; i < name.length; i++) {
        NSString *character = [name substringWithRange:NSMakeRange(i, 1)];
        [plain appendString:[character rangeOfCharacterFromSet:allowed].location != NSNotFound
                                ? character
                                : @"_"];
    }
    while ([plain rangeOfString:@".."].location != NSNotFound)
        [plain replaceOccurrencesOfString:@".."
                               withString:@"__"
                                  options:0
                                    range:NSMakeRange(0, plain.length)];
    return plain.length ? plain : @"_";
}

@implementation RDPageKey

+ (NSString *)layoutFolderForBook:(NSString *)bookIdentifier
                           layout:(NSString *)layout
                            width:(double)width
                           height:(double)height {
    return [NSString stringWithFormat:@"%@/%@-%ldx%ld", PlainName(bookIdentifier),
                                      PlainName(layout), lround(width), lround(height)];
}

+ (NSString *)pathForBook:(NSString *)bookIdentifier
                   layout:(NSString *)layout
                    width:(double)width
                   height:(double)height
                  chapter:(NSUInteger)chapter
                     page:(NSInteger)page {
    NSString *name =
        page == RDPageLast
            ? @"last"
            : (page == RDPageDone ? @"done" : [NSString stringWithFormat:@"%ld", (long)page]);
    return [NSString stringWithFormat:@"%@/%lu-%@.jpg",
                                      [self layoutFolderForBook:bookIdentifier
                                                         layout:layout
                                                          width:width
                                                         height:height],
                                      (unsigned long)chapter, name];
}

@end
