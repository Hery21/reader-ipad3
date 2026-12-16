#import "RDJSONFile.h"
#import "RDTest.h"
#import <unistd.h>

static int gCounter = 0;

static NSString *FreshPath(NSString *name) {
    NSString *directory = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-json-%d-%d", getpid(),
                                                                  gCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return [directory stringByAppendingPathComponent:name];
}

static NSData *Bytes(NSString *string) {
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

RDTest(jsonFileReportsAMissingFile) {
    RDJSONFileStatus status = RDJSONFileRead;
    RDAssertTrue([RDJSONFile readPath:FreshPath(@"none.json") status:&status] == nil);
    RDAssertEqualInt(RDJSONFileMissing, status);
}

RDTest(jsonFileReadsWhatWasWritten) {
    NSString *path = [FreshPath(@"sub")
        stringByAppendingPathComponent:@"deeper/file.json"]; // folders do not exist yet
    NSDictionary *object =
        @{@"text" : @"café 日本",
          @"list" : @[ [NSNumber numberWithInt:1], @"two" ]};
    RDAssertTrue([RDJSONFile writeObject:object toPath:path]);
    RDJSONFileStatus status = RDJSONFileMissing;
    RDAssertEqualObjects(object, [RDJSONFile readPath:path status:&status]);
    RDAssertEqualInt(RDJSONFileRead, status);
}

RDTest(jsonFileTellsGarbageFromAnUnreadablePath) {
    NSString *garbage = FreshPath(@"garbage.json");
    [Bytes(@"{ not json") writeToFile:garbage atomically:YES];
    RDJSONFileStatus status = RDJSONFileRead;
    RDAssertTrue([RDJSONFile readPath:garbage status:&status] == nil);
    RDAssertEqualInt(RDJSONFileNotJSON, status);

    NSString *folder = FreshPath(@"folder.json");
    [[NSFileManager defaultManager] createDirectoryAtPath:folder
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    RDAssertTrue([RDJSONFile readPath:folder status:&status] == nil);
    RDAssertEqualInt(RDJSONFileUnreadable, status);
}

RDTest(jsonFileSetsAFileAsideReplacingAnOlderCopy) {
    NSString *path = FreshPath(@"a.json");
    NSString *aside = [path stringByAppendingString:@".bad"];
    [Bytes(@"old") writeToFile:aside atomically:YES];
    [Bytes(@"new") writeToFile:path atomically:YES];
    RDAssertTrue([RDJSONFile setAsideFileAtPath:path]);
    RDAssertTrue(![[NSFileManager defaultManager] fileExistsAtPath:path]);
    RDAssertEqualObjects(Bytes(@"new"), [NSData dataWithContentsOfFile:aside]);
}

RDTest(jsonFileSetAsideFailsWhenThereIsNothingToMove) {
    RDAssertTrue(![RDJSONFile setAsideFileAtPath:FreshPath(@"nothing.json")]);
}

RDTest(jsonFileWriteFailsWhenTheFolderCannotBeCreated) {
    NSString *blocker = FreshPath(@"blocker");
    [Bytes(@"a file") writeToFile:blocker atomically:YES];
    RDAssertTrue(![RDJSONFile writeObject:@{@"a" : @"b"}
                                   toPath:[blocker stringByAppendingPathComponent:@"x.json"]]);
}

RDTest(jsonFileSetAsideKeepsAnExistingCopyWhenTheOriginalIsGone) {
    NSString *path = FreshPath(@"gone.json");
    NSString *aside = [path stringByAppendingString:@".bad"];
    [Bytes(@"the only copy") writeToFile:aside atomically:YES];
    RDAssertTrue(![RDJSONFile setAsideFileAtPath:path]);
    RDAssertEqualObjects(Bytes(@"the only copy"), [NSData dataWithContentsOfFile:aside]);
}
