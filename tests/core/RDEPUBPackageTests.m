#import "RDEPUBFixture.h"
#import "RDEPUBPackage.h"
#import "RDTest.h"
#import "RDZipBuilder.h"

static RDEPUBPackage *Package(NSString *metadata, NSString *manifest, NSString *spine) {
    NSString *opf = [RDEPUBFixture opfWithMetadata:metadata manifest:manifest spine:spine];
    RDZipArchive *archive = [RDEPUBFixture archiveWithOPF:opf
                                                   atPath:@"OEBPS/content.opf"
                                                    files:@{@"OEBPS/ch1.xhtml" : @"<p/>"}];
    return [RDEPUBPackage packageWithArchive:archive error:NULL];
}

static NSString *const kOneChapterManifest =
    @"<item id=\"c1\" href=\"ch1.xhtml\" media-type=\"application/xhtml+xml\"/>";
static NSString *const kOneChapterSpine = @"<itemref idref=\"c1\"/>";

RDTest(epubReadsTheMetadata) {
    NSString *metadata =
        @"<dc:title>  The Whale </dc:title><dc:creator>Herman Melville</dc:creator>"
        @"<dc:language>en</dc:language><dc:identifier id=\"id\">urn:uuid:1234</dc:identifier>";
    RDEPUBPackage *package = Package(metadata, kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(package != nil);
    RDAssertEqualObjects(@"The Whale", package.title);
    RDAssertEqualObjects(@"Herman Melville", package.author);
    RDAssertEqualObjects(@"en", package.language);
    RDAssertEqualObjects(@"urn:uuid:1234", package.identifier);
    RDAssertEqualObjects(@"OEBPS/content.opf", package.packagePath);
}

RDTest(epubMetadataIsOptional) {
    RDEPUBPackage *package = Package(@"", kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(package != nil);
    RDAssertTrue(package.title == nil);
    RDAssertTrue(package.author == nil);
}

RDTest(epubJoinsSeveralAuthors) {
    RDEPUBPackage *package =
        Package(@"<dc:creator>A. One</dc:creator><dc:creator>B. Two</dc:creator>",
                kOneChapterManifest, kOneChapterSpine);
    RDAssertEqualObjects(@"A. One, B. Two", package.author);
}

RDTest(epubUsesThePackageRootfileEvenWhenOthersComeFirst) {
    NSString *container =
        @"<container xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles>"
        @"<rootfile full-path=\"other.pdf\" media-type=\"application/pdf\"/>"
        @"<rootfile full-path=\"OEBPS/content.opf\" "
        @"media-type=\"application/oebps-package+xml\"/></rootfiles></container>";
    NSString *opf = [RDEPUBFixture opfWithMetadata:@"<dc:title>T</dc:title>"
                                          manifest:kOneChapterManifest
                                             spine:kOneChapterSpine];
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        @{
            @"name" : @"META-INF/container.xml",
            @"data" : [container dataUsingEncoding:NSUTF8StringEncoding]
        },
        @{@"name" : @"OEBPS/content.opf", @"data" : [opf dataUsingEncoding:NSUTF8StringEncoding]},
        @{@"name" : @"OEBPS/ch1.xhtml", @"data" : [@"<p/>" dataUsingEncoding:NSUTF8StringEncoding]},
    ]
                                       comment:nil];
    RDEPUBPackage *package =
        [RDEPUBPackage packageWithArchive:[RDZipArchive archiveWithData:zip error:NULL] error:NULL];
    RDAssertEqualObjects(@"T", package.title);
}

RDTest(epubWithoutAContainerIsNotAnEPUB) {
    NSData *zip =
        [RDZipBuilder zipWithEntries:@[ @{@"name" : @"readme.txt", @"data" : [NSData data]} ]
                             comment:nil];
    NSError *error = nil;
    RDAssertTrue([RDEPUBPackage packageWithArchive:[RDZipArchive archiveWithData:zip error:NULL]
                                             error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorNotAnEPUB, error.code);
}

RDTest(epubWhoseContainerPointsNowhereHasAMissingPackage) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ @{
                                    @"name" : @"META-INF/container.xml",
                                    @"data" : [[RDEPUBFixture containerPointingAt:@"gone.opf"]
                                        dataUsingEncoding:NSUTF8StringEncoding]
                                } ]
                                       comment:nil];
    NSError *error = nil;
    RDAssertTrue([RDEPUBPackage packageWithArchive:[RDZipArchive archiveWithData:zip error:NULL]
                                             error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorMissingPackage, error.code);
}

RDTest(epubWithAnUnreadablePackageIsInvalid) {
    RDZipArchive *archive = [RDEPUBFixture archiveWithOPF:@"this is not xml"
                                                   atPath:@"content.opf"
                                                    files:@{}];
    NSError *error = nil;
    RDAssertTrue([RDEPUBPackage packageWithArchive:archive error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorInvalidPackage, error.code);
}

RDTest(epubWhoseXMLIsNotAPackageIsInvalid) {
    RDZipArchive *archive = [RDEPUBFixture archiveWithOPF:@"<html><body>hello</body></html>"
                                                   atPath:@"content.opf"
                                                    files:@{}];
    NSError *error = nil;
    RDAssertTrue([RDEPUBPackage packageWithArchive:archive error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorInvalidPackage, error.code);
}

RDTest(pathResolutionIsRelativeToTheBaseFileFolder) {
    RDAssertEqualObjects(@"OEBPS/ch1.xhtml", RDEPUBResolvePath(@"OEBPS/content.opf", @"ch1.xhtml"));
    RDAssertEqualObjects(@"a/b.xhtml", RDEPUBResolvePath(@"content.opf", @"a/b.xhtml"));
    RDAssertEqualObjects(@"OEBPS/text/ch1.xhtml",
                         RDEPUBResolvePath(@"OEBPS/content.opf", @"./text/ch1.xhtml"));
    RDAssertEqualObjects(@"OEBPS/img/a.png",
                         RDEPUBResolvePath(@"OEBPS/text/ch.xhtml", @"../img/a.png"));
    RDAssertEqualObjects(@"shared/x.xhtml",
                         RDEPUBResolvePath(@"OEBPS/content.opf", @"../shared/x.xhtml"));
}

RDTest(pathResolutionDecodesPercentEscapesAndDropsFragments) {
    RDAssertEqualObjects(@"OEBPS/my chapter.xhtml",
                         RDEPUBResolvePath(@"OEBPS/content.opf", @"my%20chapter.xhtml"));
    RDAssertEqualObjects(@"OEBPS/ch1.xhtml",
                         RDEPUBResolvePath(@"OEBPS/nav.xhtml", @"ch1.xhtml#sec2"));
    RDAssertEqualObjects(@"OEBPS/ch1.xhtml",
                         RDEPUBResolvePath(@"OEBPS/nav.xhtml", @"ch1.xhtml?v=2"));
    RDAssertEqualObjects(@"sec2", RDEPUBFragmentOfHref(@"ch1.xhtml#sec2"));
    RDAssertTrue(RDEPUBFragmentOfHref(@"ch1.xhtml") == nil);
    RDAssertTrue(RDEPUBFragmentOfHref(@"ch1.xhtml#") == nil);
}

RDTest(pathResolutionTreatsALeadingSlashAsTheArchiveRoot) {
    RDAssertEqualObjects(@"OEBPS/a.xhtml", RDEPUBResolvePath(@"x/y.opf", @"/OEBPS/a.xhtml"));
}

RDTest(pathResolutionRefusesPathsThatEscapeOrLeaveTheBook) {
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"../../etc/passwd") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"content.opf", @"../x") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"http://example.com/a.xhtml") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"mailto:a@b.c") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"#top") == nil);
    RDAssertTrue(RDEPUBResolvePath(@"OEBPS/content.opf", @"..") == nil);
}

static NSString *XHTMLItem(NSString *identifier, NSString *href) {
    return [NSString
        stringWithFormat:@"<item id=\"%@\" href=\"%@\" media-type=\"application/xhtml+xml\"/>",
                         identifier, href];
}

RDTest(epubSpineFollowsTheReadingOrderNotTheManifestOrder) {
    NSString *manifest = [NSString stringWithFormat:@"%@%@%@", XHTMLItem(@"b", @"text/two.xhtml"),
                                                    XHTMLItem(@"a", @"text/one.xhtml"),
                                                    XHTMLItem(@"c", @"text/three.xhtml")];
    NSString *opf = [RDEPUBFixture
        opfWithMetadata:@""
               manifest:manifest
                  spine:@"<itemref idref=\"a\"/><itemref idref=\"b\"/><itemref idref=\"c\"/>"];
    NSDictionary *files = @{
        @"OEBPS/text/one.xhtml" : @"1",
        @"OEBPS/text/two.xhtml" : @"2",
        @"OEBPS/text/three.xhtml" : @"3"
    };
    RDEPUBPackage *package =
        [RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                 atPath:@"OEBPS/content.opf"
                                                                  files:files]
                                    error:NULL];
    NSMutableArray *paths = [NSMutableArray array];
    for (RDEPUBItem *item in package.spine)
        [paths addObject:item.path];
    NSArray *expected =
        @[ @"OEBPS/text/one.xhtml", @"OEBPS/text/two.xhtml", @"OEBPS/text/three.xhtml" ];
    RDAssertEqualObjects(expected, paths);
    RDEPUBItem *first = package.spine.firstObject;
    RDAssertEqualObjects(@"a", first.identifier);
    RDAssertEqualObjects(@"application/xhtml+xml", first.mediaType);
    RDAssertTrue(first.linear);
}

RDTest(epubSkipsSpineEntriesItCannotRead) {
    NSString *manifest =
        [NSString stringWithFormat:@"%@%@%@%@", XHTMLItem(@"ok", @"ok.xhtml"),
                                   XHTMLItem(@"gone", @"gone.xhtml"),
                                   XHTMLItem(@"web", @"http://example.com/x.xhtml"),
                                   XHTMLItem(@"up", @"../../escape.xhtml")];
    NSString *spine = @"<itemref idref=\"nothing\"/><itemref idref=\"gone\"/><itemref "
                      @"idref=\"web\"/><itemref idref=\"up\"/><itemref idref=\"ok\"/>";
    NSString *opf = [RDEPUBFixture opfWithMetadata:@"" manifest:manifest spine:spine];
    RDEPUBPackage *package =
        [RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                 atPath:@"content.opf"
                                                                  files:@{@"ok.xhtml" : @"x"}]
                                    error:NULL];
    RDAssertEqualInt(1, package.spine.count);
    RDAssertEqualObjects(@"ok.xhtml", [package.spine.firstObject path]);
}

RDTest(epubWithNothingToReadIsInvalid) {
    NSString *opf =
        [RDEPUBFixture opfWithMetadata:@""
                              manifest:XHTMLItem(@"gone", @"gone.xhtml")
                                 spine:@"<itemref idref=\"gone\"/><itemref idref=\"nope\"/>"];
    NSError *error = nil;
    RDAssertTrue([RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                          atPath:@"content.opf"
                                                                           files:@{}]
                                             error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorInvalidPackage, error.code);
    error = nil;
    NSString *emptySpine = [RDEPUBFixture opfWithMetadata:@""
                                                 manifest:XHTMLItem(@"c", @"c.xhtml")
                                                    spine:@""];
    RDAssertTrue([RDEPUBPackage
                     packageWithArchive:[RDEPUBFixture archiveWithOPF:emptySpine
                                                               atPath:@"content.opf"
                                                                files:@{@"c.xhtml" : @"x"}]
                                  error:&error] == nil);
    RDAssertEqualInt(RDEPUBErrorInvalidPackage, error.code);
}

RDTest(epubKeepsNonLinearEntriesAndMarksThem) {
    NSString *manifest = [NSString
        stringWithFormat:@"%@%@", XHTMLItem(@"a", @"a.xhtml"), XHTMLItem(@"n", @"notes.xhtml")];
    NSString *opf = [RDEPUBFixture
        opfWithMetadata:@""
               manifest:manifest
                  spine:@"<itemref idref=\"a\"/><itemref idref=\"n\" linear=\"no\"/>"];
    RDEPUBPackage *package = [RDEPUBPackage
        packageWithArchive:[RDEPUBFixture
                               archiveWithOPF:opf
                                       atPath:@"content.opf"
                                        files:@{@"a.xhtml" : @"x", @"notes.xhtml" : @"y"}]
                     error:NULL];
    RDAssertEqualInt(2, package.spine.count);
    RDAssertTrue([package.spine.firstObject linear]);
    RDAssertTrue(![package.spine.lastObject linear]);
}

RDTest(epubDecodesPercentEscapedManifestPathsAndKeepsProperties) {
    NSString *manifest = @"<item id=\"a\" href=\"my%20chapter.xhtml\" "
                         @"media-type=\"application/xhtml+xml\" properties=\"scripted  svg\"/>";
    NSString *opf = [RDEPUBFixture opfWithMetadata:@""
                                          manifest:manifest
                                             spine:@"<itemref idref=\"a\"/>"];
    RDEPUBPackage *package = [RDEPUBPackage
        packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                  atPath:@"content.opf"
                                                   files:@{@"my chapter.xhtml" : @"x"}]
                     error:NULL];
    RDEPUBItem *item = package.spine.firstObject;
    RDAssertEqualObjects(@"my chapter.xhtml", item.path);
    NSArray *expected = @[ @"scripted", @"svg" ];
    RDAssertEqualObjects(expected, item.properties);
}

RDTest(epubFindsManifestItemsByPath) {
    NSString *manifest = [NSString
        stringWithFormat:@"%@<item id=\"img\" href=\"images/a.png\" media-type=\"image/png\"/>",
                         XHTMLItem(@"a", @"a.xhtml")];
    NSString *opf = [RDEPUBFixture opfWithMetadata:@""
                                          manifest:manifest
                                             spine:@"<itemref idref=\"a\"/>"];
    RDEPUBPackage *package =
        [RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                 atPath:@"OEBPS/content.opf"
                                                                  files:@{
                                                                      @"OEBPS/a.xhtml" : @"x",
                                                                      @"OEBPS/images/a.png" : @"png"
                                                                  }]
                                    error:NULL];
    RDAssertEqualObjects(@"image/png", [[package itemForPath:@"OEBPS/images/a.png"] mediaType]);
    RDAssertTrue([package itemForPath:@"OEBPS/nope.png"] == nil);
}

static NSString *ImageItem(NSString *identifier, NSString *href, NSString *properties) {
    return [NSString
        stringWithFormat:@"<item id=\"%@\" href=\"%@\" media-type=\"image/jpeg\"%@/>", identifier,
                         href,
                         properties ? [NSString stringWithFormat:@" properties=\"%@\"", properties]
                                    : @""];
}

RDTest(epubFindsAnEPUB3CoverByItsProperty) {
    NSString *manifest =
        [NSString stringWithFormat:@"%@%@%@", XHTMLItem(@"c1", @"ch1.xhtml"),
                                   ImageItem(@"i1", @"img/inside.jpg", nil),
                                   ImageItem(@"cov", @"img/cover.jpg", @"cover-image")];
    NSString *opf = [RDEPUBFixture opfWithMetadata:@""
                                          manifest:manifest
                                             spine:@"<itemref idref=\"c1\"/>"];
    NSDictionary *files =
        @{@"OEBPS/ch1.xhtml" : @"x", @"OEBPS/img/inside.jpg" : @"a", @"OEBPS/img/cover.jpg" : @"b"};
    RDEPUBPackage *package =
        [RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                 atPath:@"OEBPS/content.opf"
                                                                  files:files]
                                    error:NULL];
    RDAssertEqualObjects(@"OEBPS/img/cover.jpg", package.coverPath);
}

RDTest(epubFindsAnEPUB2CoverByItsMetaElement) {
    NSString *manifest = [NSString stringWithFormat:@"%@%@%@", XHTMLItem(@"c1", @"ch1.xhtml"),
                                                    ImageItem(@"i1", @"img/inside.jpg", nil),
                                                    ImageItem(@"the-cover", @"img/cover.jpg", nil)];
    NSString *opf = [RDEPUBFixture opfWithMetadata:@"<meta name=\"cover\" content=\"the-cover\"/>"
                                          manifest:manifest
                                             spine:@"<itemref idref=\"c1\"/>"];
    NSDictionary *files = @{@"ch1.xhtml" : @"x", @"img/inside.jpg" : @"a", @"img/cover.jpg" : @"b"};
    RDEPUBPackage *package = [RDEPUBPackage
        packageWithArchive:[RDEPUBFixture archiveWithOPF:opf atPath:@"content.opf" files:files]
                     error:NULL];
    RDAssertEqualObjects(@"img/cover.jpg", package.coverPath);
}

RDTest(epubCoverIsNilWhenThereIsNoneOrItIsNotAnImage) {
    RDEPUBPackage *plain = Package(@"", kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(plain.coverPath == nil);
    // A cover meta that names a chapter, or something that is not in the manifest.
    RDEPUBPackage *notImage =
        Package(@"<meta name=\"cover\" content=\"c1\"/>", kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(notImage.coverPath == nil);
    RDEPUBPackage *unknown =
        Package(@"<meta name=\"cover\" content=\"zzz\"/>", kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(unknown.coverPath == nil);
}

static NSString *NavDocument(NSString *body) {
    return [NSString
        stringWithFormat:
            @"<?xml version=\"1.0\"?><!DOCTYPE html><html xmlns=\"http://www.w3.org/1999/xhtml\" "
            @"xmlns:epub=\"http://www.idpf.org/2007/ops\">"
            @"<head><title>Contents</title></head><body>%@</body></html>",
            body];
}

static RDEPUBPackage *PackageWithNav(NSString *navBody) {
    NSString *manifest =
        [NSString stringWithFormat:@"%@%@<item id=\"nav\" href=\"nav.xhtml\" "
                                   @"media-type=\"application/xhtml+xml\" properties=\"nav\"/>",
                                   XHTMLItem(@"c1", @"ch1.xhtml"), XHTMLItem(@"c2", @"ch2.xhtml")];
    NSString *opf =
        [RDEPUBFixture opfWithMetadata:@""
                              manifest:manifest
                                 spine:@"<itemref idref=\"c1\"/><itemref idref=\"c2\"/>"];
    NSDictionary *files = @{
        @"OEBPS/ch1.xhtml" : @"x",
        @"OEBPS/ch2.xhtml" : @"y",
        @"OEBPS/nav.xhtml" : NavDocument(navBody)
    };
    return [RDEPUBPackage packageWithArchive:[RDEPUBFixture archiveWithOPF:opf
                                                                    atPath:@"OEBPS/content.opf"
                                                                     files:files]
                                       error:NULL];
}

RDTest(epubReadsAnEPUB3NavigationDocument) {
    NSString *body =
        @"<nav epub:type=\"toc\"><h1>Contents</h1><ol>"
        @"<li><a href=\"ch1.xhtml\">One</a><ol><li><a href=\"ch1.xhtml#s1\">Section "
        @"<em>1.1</em></a></li></ol></li>"
        @"<li><a href=\"ch2.xhtml\">Two</a></li></ol></nav>"
        @"<nav epub:type=\"landmarks\"><ol><li><a href=\"ch1.xhtml\">Start</a></li></ol></nav>";
    RDEPUBPackage *package = PackageWithNav(body);
    RDAssertEqualInt(3, package.toc.count);
    RDEPUBTOCEntry *one = [package.toc objectAtIndex:0], *section = [package.toc objectAtIndex:1],
                   *two = [package.toc objectAtIndex:2];
    RDAssertEqualObjects(@"One", one.title);
    RDAssertEqualObjects(@"OEBPS/ch1.xhtml", one.path);
    RDAssertTrue(one.fragment == nil);
    RDAssertEqualInt(0, one.level);
    RDAssertEqualInt(0, one.spineIndex);
    RDAssertEqualObjects(@"Section 1.1", section.title);
    RDAssertEqualObjects(@"s1", section.fragment);
    RDAssertEqualInt(1, section.level);
    RDAssertEqualInt(0, section.spineIndex);
    RDAssertEqualObjects(@"Two", two.title);
    RDAssertEqualInt(1, two.spineIndex);
}

RDTest(epubTOCCollapsesWhitespaceAndKeepsHeadingsWithoutLinks) {
    NSString *body = @"<nav epub:type=\"toc\"><ol>"
                     @"<li><span>Part\n   I&nbsp;</span><ol><li><a href=\"ch1.xhtml\">  The\n  "
                     @"Start </a></li></ol></li></ol></nav>";
    RDEPUBPackage *package = PackageWithNav(body);
    RDAssertEqualInt(2, package.toc.count);
    RDEPUBTOCEntry *part = [package.toc objectAtIndex:0];
    RDAssertEqualObjects(@"Part I", part.title);
    RDAssertTrue(part.path == nil);
    RDAssertEqualInt(NSNotFound, part.spineIndex);
    RDAssertEqualObjects(@"The Start", [[package.toc objectAtIndex:1] title]);
    RDAssertEqualInt(1, [[package.toc objectAtIndex:1] level]);
}

RDTest(epubReadsAnEPUB2NCX) {
    NSString *ncx =
        @"<?xml version=\"1.0\"?><ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\" "
        @"version=\"2005-1\"><head/><docTitle><text>B</text></docTitle><navMap>"
        @"<navPoint id=\"n1\" playOrder=\"1\"><navLabel><text>One</text></navLabel><content "
        @"src=\"ch1.xhtml\"/>"
        @"<navPoint id=\"n2\" playOrder=\"2\"><navLabel><text>One-A</text></navLabel><content "
        @"src=\"ch1.xhtml#a\"/></navPoint></navPoint>"
        @"<navPoint id=\"n3\" playOrder=\"3\"><navLabel><text>Two</text></navLabel><content "
        @"src=\"ch2.xhtml\"/></navPoint></navMap></ncx>";
    NSString *manifest = [NSString
        stringWithFormat:
            @"%@%@<item id=\"ncx\" href=\"toc.ncx\" media-type=\"application/x-dtbncx+xml\"/>",
            XHTMLItem(@"c1", @"ch1.xhtml"), XHTMLItem(@"c2", @"ch2.xhtml")];
    NSString *opf =
        [RDEPUBFixture opfWithMetadata:@""
                              manifest:manifest
                                 spine:@"<itemref idref=\"c1\"/><itemref idref=\"c2\"/>"];
    NSDictionary *files = @{@"ch1.xhtml" : @"x", @"ch2.xhtml" : @"y", @"toc.ncx" : ncx};
    RDEPUBPackage *package = [RDEPUBPackage
        packageWithArchive:[RDEPUBFixture archiveWithOPF:opf atPath:@"content.opf" files:files]
                     error:NULL];
    RDAssertEqualInt(3, package.toc.count);
    RDAssertEqualObjects(@"One-A", [[package.toc objectAtIndex:1] title]);
    RDAssertEqualObjects(@"a", [[package.toc objectAtIndex:1] fragment]);
    RDAssertEqualInt(1, [[package.toc objectAtIndex:1] level]);
    RDAssertEqualInt(1, [[package.toc objectAtIndex:2] spineIndex]);
}

RDTest(epubPrefersTheNavigationDocumentAndFallsBackToTheNCX) {
    // A nav item that is not valid XML must not hide a good NCX.
    NSString *ncx = @"<ncx><navMap><navPoint><navLabel><text>From NCX</text></navLabel><content "
                    @"src=\"ch1.xhtml\"/></navPoint></navMap></ncx>";
    NSString *manifest = [NSString
        stringWithFormat:
            @"%@<item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" "
            @"properties=\"nav\"/>"
            @"<item id=\"ncx\" href=\"toc.ncx\" media-type=\"application/x-dtbncx+xml\"/>",
            XHTMLItem(@"c1", @"ch1.xhtml")];
    NSString *opf = [RDEPUBFixture opfWithMetadata:@""
                                          manifest:manifest
                                             spine:@"<itemref idref=\"c1\"/>"];
    NSDictionary *files = @{@"ch1.xhtml" : @"x", @"nav.xhtml" : @"<<< broken", @"toc.ncx" : ncx};
    RDEPUBPackage *package = [RDEPUBPackage
        packageWithArchive:[RDEPUBFixture archiveWithOPF:opf atPath:@"content.opf" files:files]
                     error:NULL];
    RDAssertEqualInt(1, package.toc.count);
    RDAssertEqualObjects(@"From NCX", [[package.toc objectAtIndex:0] title]);
}

RDTest(epubWithoutAnyContentsHasAnEmptyTOC) {
    RDEPUBPackage *package = Package(@"", kOneChapterManifest, kOneChapterSpine);
    RDAssertTrue(package != nil);
    RDAssertEqualInt(0, package.toc.count);
}

RDTest(epubUsesTheTocNavEvenWhenAnotherNavComesFirst) {
    NSString *body =
        @"<nav epub:type=\"landmarks\"><ol><li><a href=\"ch2.xhtml\">Landmark</a></li></ol></nav>"
        @"<nav epub:type=\"toc\"><ol><li><a href=\"ch1.xhtml\">Real contents</a></li></ol></nav>";
    RDEPUBPackage *package = PackageWithNav(body);
    RDAssertEqualInt(1, package.toc.count);
    RDAssertEqualObjects(@"Real contents", [[package.toc objectAtIndex:0] title]);
}

RDTest(epubTOCLinksToMissingOrExternalFilesHaveNoTarget) {
    NSString *body = @"<nav epub:type=\"toc\"><ol>"
                     @"<li><a href=\"gone.xhtml#part\">Missing file</a></li>"
                     @"<li><a href=\"http://example.com/x\">Website</a></li>"
                     @"<li><a href=\"ch1.xhtml#ok\">Fine</a></li></ol></nav>";
    RDEPUBPackage *package = PackageWithNav(body);
    RDAssertEqualInt(3, package.toc.count);
    RDEPUBTOCEntry *missing = [package.toc objectAtIndex:0];
    RDAssertEqualObjects(@"Missing file", missing.title);
    RDAssertTrue(missing.path == nil);
    RDAssertTrue(missing.fragment == nil);
    RDAssertEqualInt(NSNotFound, missing.spineIndex);
    RDAssertTrue([[package.toc objectAtIndex:1] path] == nil);
    RDAssertEqualObjects(@"ok", [[package.toc objectAtIndex:2] fragment]);
}
