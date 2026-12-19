#import "RDChapterHTML.h"
#import "RDEPUBPackage.h"
#import "RDTest.h"
#import "RDTextFlow.h"
#import "RDZipArchive.h"

static NSData *Chapter(NSString *body) {
    NSString *xhtml = [NSString
        stringWithFormat:@"<?xml version=\"1.0\" encoding=\"utf-8\"?><html "
                         @"xmlns=\"http://www.w3.org/1999/xhtml\"><head><title>T</title><style>p{"
                         @"color:red}</style></head><body>%@</body></html>",
                         body];
    return [xhtml dataUsingEncoding:NSUTF8StringEncoding];
}

static RDTextFlow *Flow(NSString *body) {
    return [RDTextFlow flowWithChapterData:Chapter(body)];
}

/// The run covering the first occurrence of `part`.
static RDTextRun *RunAt(RDTextFlow *flow, NSString *part) {
    NSUInteger index = [flow.string rangeOfString:part].location;
    for (RDTextRun *run in flow.runs)
        if (NSLocationInRange(index, run.range))
            return run;
    return nil;
}

RDTest(textFlowSeparatesParagraphsAndCollapsesWhitespace) {
    RDTextFlow *flow = Flow(@"\n  <p>  Hello \n  world </p>\n<p>Second</p>\n");
    RDAssertEqualObjects(@"Hello world\nSecond", flow.string);
}

RDTest(textFlowLeavesOutTheHeadScriptsAndStyles) {
    RDTextFlow *flow = Flow(@"<p>Shown</p><script>var x = 1;</script><style>b{}</style>");
    RDAssertEqualObjects(@"Shown", flow.string);
}

RDTest(textFlowKeepsSpacesBetweenInlineElements) {
    RDTextFlow *flow = Flow(@"<p>one <em>two</em> <b>three</b>four</p>");
    RDAssertEqualObjects(@"one two threefour", flow.string);
}

RDTest(textFlowMarksInlineLooks) {
    RDTextFlow *flow = Flow(@"<p>plain <em>slanted <strong>both</strong></em> <code>x</code> "
                            @"<sup>1</sup><sub>2</sub><u>U</u><s>Z</s></p>");
    RDAssertEqualInt(0, RunAt(flow, @"plain").traits);
    RDAssertEqualInt(RDTextTraitItalic, RunAt(flow, @"slanted").traits);
    RDAssertEqualInt(RDTextTraitItalic | RDTextTraitBold, RunAt(flow, @"both").traits);
    RDAssertEqualInt(RDTextTraitMonospace, RunAt(flow, @"x").traits);
    RDAssertEqualInt(RDTextTraitSuperscript, RunAt(flow, @"1").traits);
    RDAssertEqualInt(RDTextTraitSubscript, RunAt(flow, @"2").traits);
    RDAssertEqualInt(RDTextTraitUnderline, RunAt(flow, @"U").traits);
    RDAssertEqualInt(RDTextTraitStrike, RunAt(flow, @"Z").traits);
}

RDTest(textFlowMarksHeadingsWithTheirLevel) {
    RDTextFlow *flow = Flow(@"<h2>Title</h2><p>Body</p>");
    RDAssertEqualObjects(@"Title\nBody", flow.string);
    RDAssertEqualInt(RDTextBlockHeading, RunAt(flow, @"Title").block);
    RDAssertEqualInt(2, RunAt(flow, @"Title").headingLevel);
    RDAssertEqualInt(RDTextBlockParagraph, RunAt(flow, @"Body").block);
}

RDTest(textFlowKeepsWhitespaceInPreformattedText) {
    RDTextFlow *flow = Flow(@"<pre>a  b\nc</pre>");
    RDAssertEqualObjects(@"a  b c", flow.string);
    RDAssertEqualInt(RDTextBlockPreformatted, RunAt(flow, @"a").block);
}

RDTest(textFlowBulletsAndNumbersListItemsAndIndentsThem) {
    RDTextFlow *flow = Flow(@"<ul><li>apple</li><li>pear<ul><li>inner</li></ul></li></ul>"
                            @"<ol><li>first</li><li>second</li></ol>");
    RDAssertEqualObjects(@"• apple\n• pear\n• inner\n1. first\n2. second", flow.string);
    RDAssertEqualInt(RDTextBlockListItem, RunAt(flow, @"apple").block);
    RDAssertEqualInt(1, RunAt(flow, @"apple").indent);
    RDAssertEqualInt(2, RunAt(flow, @"inner").indent);
}

RDTest(textFlowIndentsQuotesAndCentresCentre) {
    RDTextFlow *flow = Flow(@"<blockquote><p>quoted</p></blockquote><center>mid</center>");
    RDAssertEqualInt(1, RunAt(flow, @"quoted").indent);
    RDAssertEqualInt(RDTextBlockCentered, RunAt(flow, @"mid").block);
}

RDTest(textFlowTurnsALineBreakIntoALineSeparator) {
    RDTextFlow *flow = Flow(@"<p>line one<br/>line two</p>");
    RDAssertEqualObjects(@"line one line two", flow.string);
}

RDTest(textFlowPutsImagesInlineWithTheirSource) {
    RDTextFlow *flow = Flow(@"<div><img src=\"../images/a.jpg\" alt=\"A\"/></div>"
                            @"<svg xmlns:xlink=\"http://www.w3.org/1999/xlink\"><image "
                            @"xlink:href=\"cover.png\"/></svg><p>after</p>");
    RDAssertEqualObjects(@"￼\n￼\nafter", flow.string);
    RDAssertEqualObjects(@"../images/a.jpg", RunAt(flow, @"￼").imageSource);
    RDTextRun *second = nil;
    for (RDTextRun *run in flow.runs)
        if (run.range.location == 2)
            second = run;
    RDAssertEqualObjects(@"cover.png", second.imageSource);
    RDAssertEqualInt(1, second.range.length);
}

RDTest(textFlowKeepsLinkTargets) {
    RDTextFlow *flow = Flow(@"<p>see <a href=\"notes.xhtml#n1\">note</a> here</p>");
    RDAssertEqualObjects(@"notes.xhtml#n1", RunAt(flow, @"note").href);
    RDAssertTrue(RunAt(flow, @"here").href == nil);
}

RDTest(textFlowRecordsWhereEachIdStarts) {
    RDTextFlow *flow = Flow(@"<p id=\"a\">one</p><h2 id=\"b\">two</h2><p>x <span id=\"c\"/>y</p>");
    RDAssertEqualObjects([NSNumber numberWithUnsignedInteger:0], [flow.anchors objectForKey:@"a"]);
    RDAssertEqualObjects([NSNumber numberWithUnsignedInteger:4], [flow.anchors objectForKey:@"b"]);
    RDAssertEqualObjects([NSNumber numberWithUnsignedInteger:10], [flow.anchors objectForKey:@"c"]);
}

RDTest(textFlowRunsCoverTheStringAndNeighboursDiffer) {
    RDTextFlow *flow = Flow(@"<h1>A</h1><p>b <i>c</i> d</p><p>e</p>");
    NSUInteger next = 0;
    RDTextRun *previous = nil;
    for (RDTextRun *run in flow.runs) {
        RDAssertEqualInt(next, run.range.location);
        RDAssertTrue(run.range.length > 0);
        if (previous)
            RDAssertTrue(![previous hasSameLookAs:run]);
        next = NSMaxRange(run.range);
        previous = run;
    }
    RDAssertEqualInt(flow.string.length, next);
}

RDTest(textFlowMapsIndexesToSourceOffsets) {
    // Source text of the body: "  Hello   world" (15) then "Next" (offsets 15...18).
    RDTextFlow *flow = Flow(@"<p>  Hello   world</p><p>Next</p>");
    RDAssertEqualObjects(@"Hello world\nNext", flow.string);
    RDAssertEqualInt(2, [flow sourceOffsetAtIndex:0]);   // H
    RDAssertEqualInt(7, [flow sourceOffsetAtIndex:5]);   // the kept space
    RDAssertEqualInt(10, [flow sourceOffsetAtIndex:6]);  // w
    RDAssertEqualInt(15, [flow sourceOffsetAtIndex:11]); // the added break: where Next starts
    RDAssertEqualInt(15, [flow sourceOffsetAtIndex:12]); // N
    RDAssertEqualInt(19, [flow sourceOffsetAtIndex:16]); // the end
    RDAssertEqualInt(0, [flow indexAtSourceOffset:0]);   // collapsed leading space -> H
    RDAssertEqualInt(5, [flow indexAtSourceOffset:7]);
    RDAssertEqualInt(6, [flow indexAtSourceOffset:8]); // collapsed -> w
    RDAssertEqualInt(6, [flow indexAtSourceOffset:10]);
    RDAssertEqualInt(12, [flow indexAtSourceOffset:15]);
    RDAssertEqualInt(16, [flow indexAtSourceOffset:500]);
}

RDTest(textFlowSourceOffsetsAgreeWithTheChapterTextLength) {
    NSData *data = Chapter(@"<h1>Ti&amp;tle</h1>\n<p>Some <em>text</em>&#160;here.</p>\n");
    RDTextFlow *flow = [RDTextFlow flowWithChapterData:data];
    NSUInteger length = [RDChapterHTML textLengthOfChapterData:data];
    RDAssertEqualInt(flow.string.length, [flow indexAtSourceOffset:length]);
    RDAssertEqualInt(length, [flow sourceOffsetAtIndex:flow.string.length]);
    // Every shown character round-trips.
    for (NSUInteger i = 0; i < flow.string.length; i++) {
        unichar c = [flow.string characterAtIndex:i];
        if (c != '\n')
            RDAssertEqualInt(i, [flow indexAtSourceOffset:[flow sourceOffsetAtIndex:i]]);
    }
}

RDTest(textFlowFallsBackToPlainTextForBrokenMarkup) {
    NSData *broken = [@"<html><body><p>Unclosed <b>bold<p>Next &amp; last</body></html>"
        dataUsingEncoding:NSUTF8StringEncoding];
    RDTextFlow *flow = [RDTextFlow flowWithChapterData:broken];
    RDAssertTrue([flow.string rangeOfString:@"Unclosed bold"].location != NSNotFound);
    RDAssertTrue([flow.string rangeOfString:@"Next & last"].location != NSNotFound);
    RDAssertTrue([flow.string rangeOfString:@"<"].location == NSNotFound);
}

RDTest(textFlowReadsEveryChapterOfTheRealBooks) {
    NSString *folder = @"../samples";
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder
                                                                               error:NULL]) {
        if (![[name pathExtension] isEqualToString:@"epub"])
            continue;
        RDZipArchive *archive =
            [RDZipArchive archiveAtPath:[folder stringByAppendingPathComponent:name] error:NULL];
        RDEPUBPackage *package = [RDEPUBPackage packageWithArchive:archive error:NULL];
        NSUInteger characters = 0, images = 0;
        NSDate *start = [NSDate date];
        for (RDEPUBItem *item in package.spine) {
            NSData *data = [archive dataForEntry:item.path error:NULL];
            RDTextFlow *flow = [RDTextFlow flowWithChapterData:data];
            NSUInteger length = [RDChapterHTML textLengthOfChapterData:data];
            // The counter also counts whitespace after </body>, which the flow never sees.
            NSUInteger end = [flow sourceOffsetAtIndex:flow.string.length];
            if (end > length || length - end > 8)
                RDTestFail(__FILE__, __LINE__,
                           [NSString stringWithFormat:@"%@ %@: flow ends at %lu, text is %lu", name,
                                                      item.path,
                                                      (unsigned long)[flow
                                                          sourceOffsetAtIndex:flow.string.length],
                                                      (unsigned long)length]);
            characters += flow.string.length;
            for (RDTextRun *run in flow.runs)
                if (run.imageSource)
                    images++;
        }
        printf("  [real book] %s: %lu characters, %lu images, %.0f ms\n", name.UTF8String,
               (unsigned long)characters, (unsigned long)images,
               -[start timeIntervalSinceNow] * 1000);
    }
}

RDTest(textFlowFindsTheWordAtAnIndex) {
    RDTextFlow *flow = Flow(@"<p>It’s a well-known fact, 42 times.</p>");
    NSString *s = flow.string;
    RDAssertEqualObjects(@"It’s", [s substringWithRange:[flow wordRangeAtIndex:1]]);
    RDAssertEqualObjects(@"well-known", [s substringWithRange:[flow wordRangeAtIndex:9]]);
    RDAssertEqualObjects(@"fact", [s substringWithRange:[flow wordRangeAtIndex:19]]);
    RDAssertEqualObjects(@"42", [s substringWithRange:[flow wordRangeAtIndex:24]]);
    // Not on a word: just that character.
    RDAssertEqualInt(1, [flow wordRangeAtIndex:4].length);     // the space after It's
    RDAssertEqualInt(22, [flow wordRangeAtIndex:22].location); // the comma
    RDAssertEqualInt(1, [flow wordRangeAtIndex:22].length);
    // A hyphen or apostrophe at the very start or end is not inside a word.
    RDTextFlow *edges = Flow(@"<p>-ab'</p>");
    RDAssertEqualInt(1, [edges wordRangeAtIndex:0].length);
    RDAssertEqualObjects(@"ab", [edges.string substringWithRange:[edges wordRangeAtIndex:1]]);
    RDAssertEqualInt(1, [edges wordRangeAtIndex:3].length);
    // Past the end: an empty range at the end.
    RDAssertEqualInt(s.length, [flow wordRangeAtIndex:999].location);
    RDAssertEqualInt(0, [flow wordRangeAtIndex:999].length);
}

RDTest(textFlowFindsWhereAParagraphStarts) {
    RDTextFlow *flow = Flow(@"<p>one<br/>two</p><p>three</p>");
    RDAssertEqualObjects(@"one two\nthree", flow.string);
    RDAssertEqualInt(0, [flow paragraphStartAtIndex:0]);
    RDAssertEqualInt(0, [flow paragraphStartAtIndex:5]); // a line break is not a new paragraph
    RDAssertEqualInt(0, [flow paragraphStartAtIndex:7]); // the break itself ends the paragraph
    RDAssertEqualInt(8, [flow paragraphStartAtIndex:8]);
    RDAssertEqualInt(8, [flow paragraphStartAtIndex:12]);
    RDAssertEqualInt(8, [flow paragraphStartAtIndex:999]); // past the end: the last paragraph
}

RDTest(textFlowFindsAHighlightWhereItsOffsetsSay) {
    RDTextFlow *flow = Flow(@"<p>The cat sat on the mat. The cat ran.</p>");
    NSUInteger start = [flow sourceOffsetAtIndex:4], end = [flow sourceOffsetAtIndex:7];
    NSRange found = [flow rangeOfHighlightFrom:start to:end quote:@"cat"];
    RDAssertEqualInt(4, found.location);
    RDAssertEqualInt(3, found.length);
}

RDTest(textFlowRepairsADriftedHighlightWithTheNearestCopyOfItsQuote) {
    RDTextFlow *flow = Flow(@"<p>The cat sat on the mat. The cat ran.</p>");
    // Offsets that now point at "sat": the quote "cat" is found nearby instead, the nearer copy.
    NSUInteger start = [flow sourceOffsetAtIndex:8], end = [flow sourceOffsetAtIndex:11];
    NSRange found = [flow rangeOfHighlightFrom:start to:end quote:@"cat"];
    RDAssertEqualInt(4, found.location);
    // Pointing near the second "cat" finds that one.
    start = [flow sourceOffsetAtIndex:30];
    end = [flow sourceOffsetAtIndex:33];
    RDAssertEqualInt(28, [flow rangeOfHighlightFrom:start to:end quote:@"cat"].location);
}

RDTest(textFlowKeepsTheOffsetsWhenTheQuoteIsNowhere) {
    RDTextFlow *flow = Flow(@"<p>The cat sat on the mat.</p>");
    NSUInteger start = [flow sourceOffsetAtIndex:8], end = [flow sourceOffsetAtIndex:11];
    NSRange found = [flow rangeOfHighlightFrom:start to:end quote:@"dog"];
    RDAssertEqualInt(8, found.location); // better a slightly wrong highlight than a lost one
    RDAssertEqualInt(3, found.length);
    // An empty quote (an old highlight) also keeps its offsets.
    RDAssertEqualInt(8, [flow rangeOfHighlightFrom:start to:end quote:@""].location);
}
