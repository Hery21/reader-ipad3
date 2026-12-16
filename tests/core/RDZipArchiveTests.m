#import "RDTest.h"
#import "RDZipArchive.h"
#import "RDZipBuilder.h"

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

static NSDictionary *Entry(NSString *name, NSString *content) {
    return @{@"name" : name, @"data" : Bytes(content)};
}

RDTest(zipListsEntryNamesInOrder) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[
        Entry(@"mimetype", @"application/epub+zip"), Entry(@"META-INF/container.xml", @"<c/>")
    ]
                                       comment:nil];
    NSError *error = nil;
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:&error];
    RDAssertTrue(archive != nil);
    NSArray *expected = @[ @"mimetype", @"META-INF/container.xml" ];
    RDAssertEqualObjects(expected, archive.entryNames);
    RDAssertTrue([archive hasEntry:@"mimetype"]);
    RDAssertTrue(![archive hasEntry:@"nope"]);
}

RDTest(zipReadsAStoredEntry) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a.txt", @"hello") ] comment:nil];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSError *error = nil;
    RDAssertEqualObjects(Bytes(@"hello"), [archive dataForEntry:@"a.txt" error:&error]);
    RDAssertTrue(error == nil);
}

RDTest(zipReadsAnEmptyEntry) {
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"empty", @"") ] comment:nil];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    NSData *data = [archive dataForEntry:@"empty" error:NULL];
    RDAssertTrue(data != nil);
    RDAssertEqualInt(0, data.length);
}

RDTest(zipReportsAMissingEntry) {
    RDZipArchive *archive = [RDZipArchive
        archiveWithData:[RDZipBuilder zipWithEntries:@[ Entry(@"a", @"x") ] comment:nil]
                  error:NULL];
    NSError *error = nil;
    RDAssertTrue([archive dataForEntry:@"b" error:&error] == nil);
    RDAssertEqualInt(RDZipErrorEntryNotFound, error.code);
}

RDTest(zipRejectsDataThatIsNotAnArchive) {
    NSError *error = nil;
    RDAssertTrue([RDZipArchive archiveWithData:Bytes(@"this is definitely not a zip file")
                                         error:&error] == nil);
    RDAssertEqualInt(RDZipErrorNotAnArchive, error.code);
    error = nil;
    RDAssertTrue([RDZipArchive archiveWithData:[NSData data] error:&error] == nil);
    RDAssertEqualInt(RDZipErrorNotAnArchive, error.code);
}

RDTest(zipFindsTheEndRecordBehindALongComment) {
    NSMutableString *comment = [NSMutableString string];
    for (int i = 0; i < 3000; i++)
        [comment appendString:@"c"];
    NSData *zip = [RDZipBuilder zipWithEntries:@[ Entry(@"a", @"x") ] comment:comment];
    RDZipArchive *archive = [RDZipArchive archiveWithData:zip error:NULL];
    RDAssertEqualObjects(Bytes(@"x"), [archive dataForEntry:@"a" error:NULL]);
}
