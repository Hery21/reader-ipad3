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
