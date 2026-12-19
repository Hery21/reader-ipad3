#import "RDTest.h"
#import "RDXMLElement.h"

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

RDTest(xmlParsesNestedElementsAndAttributes) {
    NSError *error = nil;
    RDXMLElement *root = [RDXMLElement parseData:Bytes(@"<a x='1'><b y=\"2\">hi</b><b/></a>")
                                           error:&error];
    RDAssertTrue(root != nil);
    RDAssertEqualObjects(@"a", root.name);
    RDAssertEqualObjects(@"1", [root attribute:@"x"]);
    RDAssertEqualInt(2, root.children.count);
    RDAssertEqualObjects(@"hi", [[root firstChildNamed:@"b"] text]);
    RDAssertEqualObjects(@"2", [[root firstChildNamed:@"b"] attribute:@"y"]);
    RDAssertTrue([root attribute:@"missing"] == nil);
    RDAssertTrue([root firstChildNamed:@"zzz"] == nil);
}

RDTest(xmlUsesLocalNamesSoPrefixesDoNotMatter) {
    NSString *xml =
        @"<package xmlns='http://www.idpf.org/2007/opf' "
        @"xmlns:dc='http://purl.org/dc/elements/1.1/' xmlns:epub='http://www.idpf.org/2007/ops'>"
        @"<metadata><dc:title>Moby</dc:title></metadata><nav epub:type='toc'/></package>";
    RDXMLElement *root = [RDXMLElement parseData:Bytes(xml) error:NULL];
    RDAssertEqualObjects(@"Moby",
                         [[[root firstChildNamed:@"metadata"] firstChildNamed:@"title"] text]);
    RDAssertEqualObjects(@"toc", [[root firstChildNamed:@"nav"] attribute:@"type"]);
}

RDTest(xmlDecodesEntitiesAndKeepsUnicode) {
    RDXMLElement *root =
        [RDXMLElement parseData:Bytes(@"<t>Tom &amp; Jerry &lt;3 café &#8212; 日本</t>")
                          error:NULL];
    RDAssertEqualObjects(@"Tom & Jerry <3 café — 日本", root.text);
}

RDTest(xmlAllTextJoinsTextAcrossNestedElementsInOrder) {
    RDXMLElement *root =
        [RDXMLElement parseData:Bytes(@"<a>Chapter <em>One</em> and <b>Two</b>!</a>") error:NULL];
    RDAssertEqualObjects(@"Chapter One and Two!", root.allText);
}

RDTest(xmlFindsDescendantsInDocumentOrder) {
    RDXMLElement *root =
        [RDXMLElement parseData:Bytes(@"<r><x><i>1</i></x><i>2</i><y><z><i>3</i></z></y></r>")
                          error:NULL];
    NSMutableArray *found = [NSMutableArray array];
    for (RDXMLElement *element in [root descendantsNamed:@"i"])
        [found addObject:element.text];
    NSArray *expected = @[ @"1", @"2", @"3" ];
    RDAssertEqualObjects(expected, found);
    RDAssertEqualInt(2, [root childrenNamed:@"i"].count + [root childrenNamed:@"x"].count);
}

RDTest(xmlRejectsMalformedInputWithAnError) {
    NSArray *bad = @[ @"<a><b></a>", @"<a>", @"not xml at all", @"", @"<a></a><b></b>" ];
    for (NSString *xml in bad) {
        NSError *error = nil;
        RDAssertTrue([RDXMLElement parseData:Bytes(xml) error:&error] == nil);
        RDAssertTrue(error != nil);
    }
}

RDTest(xmlToleratesADoctypeAndCommonHTMLEntities) {
    NSString *xml = @"<?xml version=\"1.0\"?>\n<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.1//EN\" "
                    @"\"http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd\">\n"
                    @"<html><body><p>a&nbsp;b &mdash; c&hellip;</p></body></html>";
    RDXMLElement *root = [RDXMLElement parseData:Bytes(xml) error:NULL];
    RDAssertTrue(root != nil);
    RDAssertEqualObjects(@"a b — c…", [[[root firstChildNamed:@"body"] firstChildNamed:@"p"] text]);
}

RDTest(xmlContentKeepsTextAndElementsInDocumentOrder) {
    RDXMLElement *root = [RDXMLElement parseData:Bytes(@"<p>one <b>two</b> three</p>") error:NULL];
    NSArray *content = root.content;
    RDAssertEqualInt(3, content.count);
    RDAssertEqualObjects(@"one ", [content objectAtIndex:0]);
    RDAssertEqualObjects(@"b", [(RDXMLElement *)[content objectAtIndex:1] name]);
    RDAssertEqualObjects(@" three", [content objectAtIndex:2]);
}
