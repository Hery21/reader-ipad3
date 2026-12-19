#import "RDChapterHTML.h"
#import "RDTest.h"

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

// ---- how much text a chapter holds ----

static NSUInteger TextLength(NSString *chapter) {
    return [RDChapterHTML textLengthOfChapterData:Bytes(chapter)];
}

RDTest(textLengthCountsTheCharactersOfTheBody) {
    RDAssertEqualInt(11,
                     TextLength(@"<html><head><title>Ignored title</title></head><body><p>Hello "
                                @"<b>world</b></p></body></html>"));
    RDAssertEqualInt(0, TextLength(@"<html><body></body></html>"));
    RDAssertEqualInt(0, TextLength(@""));
}

RDTest(textLengthCountsAnEntityAsOneCharacter) {
    RDAssertEqualInt(8,
                     TextLength(@"<body>a&amp;b&#8217;c &lt;d</body>")); // a & b \u2019 c space < d
}

RDTest(textLengthSkipsScriptsStylesAndComments) {
    NSString *chapter = @"<body>one<script>var x = 'lots of code';</script><style>p { color: red "
                        @"}</style><!-- a <b>comment</b> -->two</body>";
    RDAssertEqualInt(6, TextLength(chapter));
}

RDTest(textLengthCountsWhitespaceBetweenTagsLikeThePageDoes) {
    RDAssertEqualInt(
        6,
        TextLength(@"<body><p>a</p>\n  <p>b</p>\n</body>")); // a, newline, two spaces, b, newline
}

RDTest(textLengthWorksOnAFragmentWithNoBodyTag) {
    RDAssertEqualInt(5, TextLength(@"<p>Hello</p>"));
}

RDTest(textLengthHandlesAttributesWithGreaterThanSigns) {
    RDAssertEqualInt(4, TextLength(@"<body><a title=\"1 > 0\" href='x>y'>link</a></body>"));
}

RDTest(textLengthTreatsALoneAmpersandAsACharacter) {
    RDAssertEqualInt(
        21, TextLength(
                @"<body>AT&T is great; really</body>")); // the ; is too far away to end an entity
}

RDTest(chapterTextLengthCountsAWindowsLineEndingAsOneCharacter) {
    // Parsers (and so the page) turn "\r\n" and a lone "\r" into "\n".
    RDAssertEqualInt(3, [RDChapterHTML textLengthOfChapterData:Bytes(@"<body>a\r\nb</body>")]);
    RDAssertEqualInt(3, [RDChapterHTML textLengthOfChapterData:Bytes(@"<body>a\rb</body>")]);
}
