#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A small XML tree, enough to read EPUB files (container, OPF, NCX, nav XHTML).
/// Element and attribute names are local names: `dc:title` is `title`, `epub:type` is `type`,
/// so a book's choice of namespace prefix does not matter.
@interface RDXMLElement : NSObject {
  @private
    NSString *_name;
    NSDictionary *_attributes;
    NSMutableArray *_content; // NSString and RDXMLElement, in document order
}

/// Returns nil and sets `error` if the data is not one well-formed XML document.
+ (nullable RDXMLElement *)parseData:(NSData *)data error:(NSError **)error;

@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *attributes;
@property (nonatomic, readonly) NSArray<RDXMLElement *> *children;
/// Text (NSString) and child elements (RDXMLElement), in document order.
@property (nonatomic, readonly) NSArray *content;

/// This element's own text, without its children's.
@property (nonatomic, readonly) NSString *text;
/// All text under this element, in document order.
@property (nonatomic, readonly) NSString *allText;

- (nullable NSString *)attribute:(NSString *)name;
- (nullable RDXMLElement *)firstChildNamed:(NSString *)name;
- (NSArray<RDXMLElement *> *)childrenNamed:(NSString *)name;
/// Every element named `name` below this one, in document order.
- (NSArray<RDXMLElement *> *)descendantsNamed:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
