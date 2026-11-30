#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Different CAD apps declare different identifiers for the same filename tags.
int main(void) {
    @autoreleasepool {
        NSMutableOrderedSet *identifiers = [NSMutableOrderedSet orderedSet];
        for (NSString *ext in @[@"step", @"stp"]) {
            for (UTType *type in [UTType typesWithTag:ext tagClass:UTTagClassFilenameExtension conformingToType:nil]) {
                if (type.declared && [type.tags[UTTagClassFilenameExtension] containsObject:ext])
                    [identifiers addObject:type.identifier];
            }
        }
        for (NSString *identifier in identifiers) puts(identifier.UTF8String);
    }
    return 0;
}
