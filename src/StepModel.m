#import "StepModel.h"
#import "MeshCache.h"

extern SCNGeometry *StepPreviewReadNativeGeometry(NSData *source);

static SCNNode *ImportFailure(NSString *message, NSError **error) {
    if (error) *error = [NSError errorWithDomain:@"StepPreview" code:1
        userInfo:@{NSLocalizedDescriptionKey: message}];
    return nil;
}

SCNNode *LoadStepModel(NSURL *file, NSURL *cacheDirectory, NSError **error) {
    NSData *input = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:error];
    if (!input) return nil;
    if (!input.length) return ImportFailure(@"This file is empty.", error);
    NSURL *cacheFile = MeshCacheFile(cacheDirectory, input);
    SCNNode *cached = ReadMeshCache(cacheFile);
    if (cached) return cached;
    SCNGeometry *geometry = StepPreviewReadNativeGeometry(input);
    if (!geometry) return ImportFailure(@"The native STEP reader could not create a surface mesh for this file.", error);
    SCNNode *model = [SCNNode node];
    SCNMaterial *material = [SCNMaterial material];
    material.diffuse.contents = [NSColor colorWithSRGBRed:0.68 green:0.68 blue:0.68 alpha:1];
    material.lightingModelName = SCNLightingModelBlinn;
    material.specular.contents = [NSColor colorWithWhite:0.28 alpha:1];
    material.shininess = 0.22;
    material.doubleSided = YES;
    geometry.firstMaterial = material;
    [model addChildNode:[SCNNode nodeWithGeometry:geometry]];
    WriteMeshCache(cacheFile, model);
    return model;
}

static void AddDirectionalLight(SCNScene *scene, SCNVector3 directionFrom, CGFloat intensity, CGFloat kelvin) {
    SCNNode *node = [SCNNode node];
    node.light = [SCNLight light];
    node.light.type = SCNLightTypeDirectional;
    node.light.intensity = intensity;
    node.light.temperature = kelvin;
    node.position = directionFrom;
    [node lookAt:SCNVector3Make(0, 0, 0)];
    [scene.rootNode addChildNode:node];
}

SCNScene *CreateStepScene(SCNNode *model, SCNNode **pointOfView) {
    SCNScene *scene = [SCNScene scene];
    // Map CAD's Z-up into SceneKit's Y-up coordinate system.
    model.eulerAngles = SCNVector3Make(-M_PI_2, 0, 0);
    [scene.rootNode addChildNode:model];
    SCNNode *camera = [SCNNode node];
    camera.camera = [SCNCamera camera];
    camera.camera.fieldOfView = 35;
    camera.camera.zNear = 0.001;
    camera.camera.zFar = 1000;
    SCNVector3 center;
    CGFloat radius;
    [model getBoundingSphereCenter:&center radius:&radius];
    CGFloat distance = fmax(radius, 0.01) * 3.8;
    camera.position = SCNVector3Make(distance * 0.6, distance * 0.48, distance * 0.64);
    [camera lookAt:SCNVector3Make(0, 0, 0)];
    [scene.rootNode addChildNode:camera];
    // A broad highlight reveals fillets. Fill from the opposite side keeps
    // recessed and back-facing surfaces readable as the user orbits the part.
    SCNNode *ambient = [SCNNode node];
    ambient.light = [SCNLight light];
    ambient.light.type = SCNLightTypeAmbient;
    ambient.light.intensity = 190;
    [scene.rootNode addChildNode:ambient];
    AddDirectionalLight(scene, SCNVector3Make(-3, 5, 4), 730, 6100);
    AddDirectionalLight(scene, SCNVector3Make(4, 1, 2), 230, 7100);
    AddDirectionalLight(scene, SCNVector3Make(1, 3, -4), 410, 6500);
    *pointOfView = camera;
    return scene;
}
