#import <Cocoa/Cocoa.h>

int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app activateIgnoringOtherApps:YES];
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"STEP Preview";
        alert.informativeText = @"Select a .step or .stp file in Finder and press Space. Drag to rotate the model and scroll to zoom.\n\nYou can enable STEP Preview in System Settings under General → Login Items & Extensions → Quick Look.";
        [alert addButtonWithTitle:@"Done"];
        [alert runModal];
    }
    return 0;
}
