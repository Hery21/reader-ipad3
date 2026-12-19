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

/// Index just past the `>` that ends the tag starting at `from` (which points at "<"), skipping
/// quoted values.
static NSUInteger EndOfTag(NSString *text, NSUInteger from) {
    unichar quote = 0;
    for (NSUInteger i = from + 1; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (quote) {
            if (c == quote)
                quote = 0;
        } else if (c == '"' || c == '\'')
            quote = c;
        else if (c == '>')
            return i + 1;
    }
    return text.length;
}

static BOOL HasPrefixAt(NSString *text, NSUInteger at, NSString *prefix) {
    return at + prefix.length <= text.length &&
           [text compare:prefix
                 options:NSCaseInsensitiveSearch
                   range:NSMakeRange(at, prefix.length)] == NSOrderedSame;
}

/// Index of the end of `<name ...>...</name>` starting at `from`.
static NSUInteger EndOfElement(NSString *text, NSUInteger from, NSString *name) {
    NSRange close = [text rangeOfString:[@"</" stringByAppendingString:name]
                                options:NSCaseInsensitiveSearch
                                  range:NSMakeRange(from, text.length - from)];
    return close.location == NSNotFound ? text.length : EndOfTag(text, close.location);
}

+ (NSUInteger)textLengthOfChapterData:(NSData *)data {
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] ?: @"";
    NSUInteger i = 0, count = 0, length = text.length;
    NSRegularExpression *body =
        [NSRegularExpression regularExpressionWithPattern:@"<body(\\s[^>]*)?>"
                                                  options:NSRegularExpressionCaseInsensitive
                                                    error:NULL];
    NSTextCheckingResult *match = [body firstMatchInString:text
                                                   options:0
                                                     range:NSMakeRange(0, length)];
    if (match)
        i = NSMaxRange(match.range);
    while (i < length) {
        unichar c = [text characterAtIndex:i];
        if (c == '<') {
            if (HasPrefixAt(text, i, @"<!--")) {
                NSRange end = [text rangeOfString:@"-->"
                                          options:0
                                            range:NSMakeRange(i, length - i)];
                i = end.location == NSNotFound ? length : NSMaxRange(end);
            } else if (HasPrefixAt(text, i, @"<script")) {
                i = EndOfElement(text, i, @"script");
            } else if (HasPrefixAt(text, i, @"<style")) {
                i = EndOfElement(text, i, @"style");
            } else {
                i = EndOfTag(text, i);
            }
        } else if (c == '&') {
            NSRange end = [text rangeOfString:@";"
                                      options:0
                                        range:NSMakeRange(i, MIN((NSUInteger)10, length - i))];
            i = end.location == NSNotFound ? i + 1 : NSMaxRange(end);
            count++;
        } else {
            // "\r\n" reaches the page as one "\n": count only the "\n".
            if (!(c == '\r' && i + 1 < length && [text characterAtIndex:i + 1] == '\n'))
                count++;
            i++;
        }
    }
    return count;
}

@end
