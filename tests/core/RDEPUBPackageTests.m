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
