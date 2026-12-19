#import "RDScrollStrip.h"

@implementation RDScrollStrip

@synthesize firstChapter = _firstChapter;

- (instancetype)initWithChapter:(NSUInteger)chapter pageCount:(NSUInteger)pageCount {
    if ((self = [super init])) {
        _firstChapter = chapter;
        _pageCounts = [[NSMutableArray alloc]
            initWithObjects:[NSNumber numberWithUnsignedInteger:pageCount], nil];
    }
    return self;
}

#if !__has_feature(objc_arc)
- (void)dealloc {
    [_pageCounts release];
    [super dealloc];
}
#endif

- (void)prependChapterWithPageCount:(NSUInteger)pageCount {
    [_pageCounts insertObject:[NSNumber numberWithUnsignedInteger:pageCount] atIndex:0];
    _firstChapter--;
}

- (void)appendChapterWithPageCount:(NSUInteger)pageCount {
    [_pageCounts addObject:[NSNumber numberWithUnsignedInteger:pageCount]];
}

- (NSUInteger)dropFirstChapter {
    if (_pageCounts.count < 2)
        return 0;
    NSUInteger count = [[_pageCounts objectAtIndex:0] unsignedIntegerValue];
    [_pageCounts removeObjectAtIndex:0];
    _firstChapter++;
    return count;
}

- (NSUInteger)dropLastChapter {
    if (_pageCounts.count < 2)
        return 0;
    NSUInteger count = [[_pageCounts lastObject] unsignedIntegerValue];
    [_pageCounts removeLastObject];
    return count;
}

- (NSUInteger)lastChapter {
    return _firstChapter + _pageCounts.count - 1;
}

- (NSUInteger)chapterCount {
    return _pageCounts.count;
}

- (NSUInteger)rowCount {
    NSUInteger rows = 0;
    for (NSNumber *count in _pageCounts)
        rows += [count unsignedIntegerValue];
    return rows;
}

- (NSUInteger)rowOfChapter:(NSUInteger)chapter page:(NSUInteger)page {
    if (chapter < _firstChapter || chapter > self.lastChapter)
        return NSNotFound;
    NSUInteger row = 0;
    for (NSUInteger i = 0; i < chapter - _firstChapter; i++)
        row += [[_pageCounts objectAtIndex:i] unsignedIntegerValue];
    if (page >= [[_pageCounts objectAtIndex:chapter - _firstChapter] unsignedIntegerValue])
        return NSNotFound;
    return row + page;
}

- (BOOL)getChapter:(NSUInteger *)chapter page:(NSUInteger *)page atRow:(NSUInteger)row {
    for (NSUInteger i = 0; i < _pageCounts.count; i++) {
        NSUInteger count = [[_pageCounts objectAtIndex:i] unsignedIntegerValue];
        if (row < count) {
            *chapter = _firstChapter + i;
            *page = row;
            return YES;
        }
        row -= count;
    }
    return NO;
}

@end
