#import "RDChapterHTML.h"

static NSString *Replaced(NSString *text, NSString *pattern) {
    NSRegularExpression *expression =
        [NSRegularExpression regularExpressionWithPattern:pattern
                                                  options:NSRegularExpressionCaseInsensitive
                                                    error:NULL];
    return [expression stringByReplacingMatchesInString:text
                                                options:0
                                                  range:NSMakeRange(0, text.length)
                                           withTemplate:@""];
}

/// Inserts `insertion` just after the first match of `pattern`; returns nil if there is no match.
static NSString *InsertedAfter(NSString *text, NSString *pattern, NSString *insertion) {
    NSRegularExpression *expression =
        [NSRegularExpression regularExpressionWithPattern:pattern
                                                  options:NSRegularExpressionCaseInsensitive
                                                    error:NULL];
    NSTextCheckingResult *match = [expression firstMatchInString:text
                                                         options:0
                                                           range:NSMakeRange(0, text.length)];
    if (!match)
        return nil;
    NSUInteger at = NSMaxRange(match.range);
    return [NSString stringWithFormat:@"%@%@%@", [text substringToIndex:at], insertion,
                                      [text substringFromIndex:at]];
}

static NSString *InsertedBefore(NSString *text, NSString *pattern, NSString *insertion) {
    NSRegularExpression *expression =
        [NSRegularExpression regularExpressionWithPattern:pattern
                                                  options:NSRegularExpressionCaseInsensitive
                                                    error:NULL];
    NSTextCheckingResult *match = [expression firstMatchInString:text
                                                         options:0
                                                           range:NSMakeRange(0, text.length)];
    if (!match)
        return nil;
    return [NSString stringWithFormat:@"%@%@%@", [text substringToIndex:match.range.location],
                                      insertion, [text substringFromIndex:match.range.location]];
}

@implementation RDChapterHTML

+ (NSString *)htmlFromChapterData:(NSData *)data
                              css:(NSString *)css
                      scriptNames:(NSArray *)scriptNames {
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] ?: @"";
    text = Replaced(Replaced(text, @"^\\s*<\\?xml[^>]*\\?>"), @"<!DOCTYPE[^>]*>");

    // A "</style" in the CSS would end our style element early.
    NSString *safeCSS = [css stringByReplacingOccurrencesOfString:@"</" withString:@"<\\/"];
    NSString *head = [NSString
        stringWithFormat:@"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, "
                         @"user-scalable=no\"><style id=\"rd-style\">%@</style>",
                         safeCSS];
    NSMutableString *scripts = [NSMutableString string];
    for (NSString *name in scriptNames)
        [scripts appendFormat:@"<script src=\"%@\"></script>", name];

    NSString *page = InsertedAfter(text, @"<head(\\s[^>]*)?>", head);
    if (!page)
        page = InsertedBefore(text, @"<body(\\s[^>]*)?>",
                              [NSString stringWithFormat:@"<head>%@</head>", head]);
    if (!page)
        page = [NSString stringWithFormat:@"<html><head>%@</head><body>%@</body></html>", head,
                                          text]; // a bare fragment

    NSRange lastBody = [page rangeOfString:@"</body"
                                   options:NSBackwardsSearch | NSCaseInsensitiveSearch];
    page = lastBody.location == NSNotFound
               ? [page stringByAppendingString:scripts]
               : [NSString stringWithFormat:@"%@%@%@", [page substringToIndex:lastBody.location],
                                            scripts, [page substringFromIndex:lastBody.location]];
    return [@"<!DOCTYPE html>" stringByAppendingString:page];
}

@end
