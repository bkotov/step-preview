#import <QuickLookUI/QuickLookUI.h>
#import "StepModel.h"

// Keep Space and Escape available to the Quick Look panel during mouse interaction.
@interface ModelView : SCNView
@end
@implementation ModelView
- (BOOL)acceptsFirstResponder { return NO; }
@end

@interface PreviewController : NSViewController <QLPreviewingController>
@property(nonatomic) NSUInteger currentRequest;
@property(nonatomic, strong) NSTextField *errorLabel;
@end

@implementation PreviewController
- (void)loadView {
    SCNView *view = [[ModelView alloc] initWithFrame:NSMakeRect(0, 0, 760, 560)];
    // Let Quick Look supply the same appearance-dependent backdrop as its STL viewer.
    view.backgroundColor = NSColor.clearColor;
    view.antialiasingMode = SCNAntialiasingModeMultisampling4X;
    view.allowsCameraControl = YES;
    self.errorLabel = [NSTextField wrappingLabelWithString:@""];
    self.errorLabel.alignment = NSTextAlignmentCenter;
    self.errorLabel.textColor = NSColor.labelColor;
    self.errorLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.errorLabel.hidden = YES;
    [view addSubview:self.errorLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.errorLabel.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
        [self.errorLabel.centerYAnchor constraintEqualToAnchor:view.centerYAnchor],
        [self.errorLabel.widthAnchor constraintLessThanOrEqualToAnchor:view.widthAnchor multiplier:0.85]
    ]];
    self.view = view;
    self.preferredContentSize = view.frame.size;
}

- (void)displayModel:(SCNNode *)model error:(NSError *)error {
    SCNView *view = (SCNView *)self.view;
    self.errorLabel.stringValue = error ?
        [NSString stringWithFormat:@"Unable to preview this STEP file.\n%@", error.localizedDescription] : @"";
    self.errorLabel.hidden = error == nil;
    SCNNode *camera = nil;
    view.scene = model ? CreateStepScene(model, &camera) : nil;
    view.pointOfView = camera;
    if (model) view.defaultCameraController.target = SCNVector3Make(0, 0, 0);
}

- (void)preparePreviewOfFileAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))handler {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSUInteger request = ++self.currentRequest;
        [self displayModel:nil error:nil];
        [self loadFile:url request:request completionHandler:handler];
    });
}

- (void)loadFile:(NSURL *)url request:(NSUInteger)request completionHandler:(void (^)(NSError *))handler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSURL *cache = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        SCNNode *model = LoadStepModel(url, cache, &error);
        if (scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (request == self.currentRequest) [self displayModel:model error:error];
            handler(nil);
        });
    });
}
@end
