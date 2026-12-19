#import "RDChapterHTML.h"
#import "RDTest.h"

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}
static BOOL Contains(NSString *text, NSString *part) {
    return [text rangeOfString:part].location != NSNotFound;
}
static NSUInteger IndexOf(NSString *text, NSString *part) {
    return [text rangeOfString:part].location;
}

static NSString *Prepare(NSString *chapter) {
    return [RDChapterHTML htmlFromChapterData:Bytes(chapter)
                                          css:@"body{color:red}"
                                  scriptNames:@[ @"anchor.js", @"reader.js" ]];
}

RDTest(chapterHTMLAddsTheStyleAndScriptsToTheHead) {
    NSString *html = Prepare(
        @"<?xml version=\"1.0\"?><!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.1//EN\" \"x.dtd\">"
        @"<html "
        @"xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>T</title></head><body><p>Hello</p></"
        @"body></html>");
    RDAssertTrue([html hasPrefix:@"<!DOCTYPE html>"]);
    RDAssertTrue(!Contains(html, @"<?xml"));
    RDAssertTrue(!Contains(html, @"XHTML 1.1"));
    RDAssertTrue(Contains(html, @"<style id=\"rd-style\">body{color:red}</style>"));
    RDAssertTrue(Contains(html, @"<script src=\"anchor.js\"></script>"));
    RDAssertTrue(Contains(html, @"<script src=\"reader.js\"></script>"));
    RDAssertTrue(Contains(html, @"name=\"viewport\""));
    RDAssertTrue(IndexOf(html, @"rd-style") < IndexOf(html, @"</head>"));    // inside the head
    RDAssertTrue(IndexOf(html, @"anchor.js") < IndexOf(html, @"reader.js")); // in the order given
    RDAssertTrue(Contains(html, @"<p>Hello</p>"));
}

RDTest(chapterHTMLScriptsRunAfterTheBookSoTheyCanSeeIt) {
    NSString *html = Prepare(@"<html><head></head><body><p>Hello</p></body></html>");
    // Scripts go at the end of the body, where the whole chapter already exists.
    RDAssertTrue(IndexOf(html, @"anchor.js") > IndexOf(html, @"<p>Hello</p>"));
    RDAssertTrue(IndexOf(html, @"anchor.js") < IndexOf(html, @"</body>"));
}

RDTest(chapterHTMLCopesWithAHeadWithAttributesAndOddCase) {
    NSString *html =
        Prepare(@"<HTML><HEAD profile=\"x\"><TITLE>T</TITLE></HEAD><BODY><p>Hi</p></BODY></HTML>");
    RDAssertTrue(Contains(html, @"rd-style"));
    RDAssertTrue(IndexOf(html, @"rd-style") > IndexOf(html, @"<HEAD profile=\"x\">"));
    RDAssertTrue(IndexOf(html, @"rd-style") < IndexOf(html, @"</HEAD>"));
    RDAssertTrue(IndexOf(html, @"reader.js") < IndexOf(html, @"</BODY>"));
}

RDTest(chapterHTMLBuildsAHeadAndBodyWhenMissing) {
    NSString *noHead = Prepare(@"<html><body><p>No head</p></body></html>");
    RDAssertTrue(Contains(noHead, @"rd-style"));
    RDAssertTrue(IndexOf(noHead, @"rd-style") < IndexOf(noHead, @"<body>"));
    RDAssertEqualInt(1, [noHead componentsSeparatedByString:@"<body"].count -
                            1); // not wrapped in a second body
    NSString *fragment = Prepare(@"<p>Just a fragment</p>");
    RDAssertTrue(Contains(fragment, @"rd-style"));
    RDAssertTrue(Contains(fragment, @"Just a fragment"));
    RDAssertTrue(Contains(fragment, @"reader.js"));
    NSString *empty = Prepare(@"");
    RDAssertTrue(Contains(empty, @"rd-style"));
}

RDTest(chapterHTMLCannotBeBrokenOutOfByTheStylesheet) {
    NSString *html =
        [RDChapterHTML htmlFromChapterData:Bytes(@"<html><head></head><body>x</body></html>")
                                       css:@"a{} </style><script>alert(1)</script>"
                               scriptNames:@[]];
    RDAssertTrue(!Contains(html, @"</style><script>alert"));
    RDAssertEqualInt(1, [html componentsSeparatedByString:@"</style>"].count -
                            1); // only our own closing tag
}

RDTest(chapterHTMLReadsOtherEncodingsWithoutDroppingTheChapter) {
    // Latin-1 bytes that are not valid UTF-8.
    const uint8_t bytes[] = {'<', 'p', '>', 'c', 'a', 'f', 0xE9, '<', '/', 'p', '>'};
    NSString *html = [RDChapterHTML htmlFromChapterData:[NSData dataWithBytes:bytes
                                                                       length:sizeof bytes]
                                                    css:@""
                                            scriptNames:@[]];
    RDAssertTrue(Contains(html, @"café"));
}

RDTest(chapterHTMLKeepsTheBodyTextIntact) {
    NSString *chapter = @"<html><head><title>x</title></head><body><h1>Chapter "
                        @"<em>One</em></h1><p>It&#8217;s a “quote” &amp; more.</p></body></html>";
    NSString *html = Prepare(chapter);
    RDAssertTrue(
        Contains(html, @"<h1>Chapter <em>One</em></h1><p>It&#8217;s a “quote” &amp; more.</p>"));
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
