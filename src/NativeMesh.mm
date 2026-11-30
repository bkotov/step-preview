// Native preview reader. Keep each face's CAD topology private while repairing
// its trimming curves, so adjacent faces can be meshed on different cores.
#import <SceneKit/SceneKit.h>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepGProp.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRep_Tool.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <STEPControl_Reader.hxx>
#include <ShapeFix_Shape.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <algorithm>
#include <array>
#include <limits>
#include <sstream>
#include <vector>

namespace {
using Float3 = std::array<float, 3>;
struct FaceMesh {
    std::vector<gp_Pnt> points;
    std::vector<Float3> normals;
    std::vector<uint32_t> indices;
    double omittedArea = 0;
};

bool AppendTriangles(const TopoDS_Face &face, FaceMesh &mesh) {
    TopLoc_Location location;
    auto triangles = BRep_Tool::Triangulation(face, location);
    if (triangles.IsNull() || !triangles->NbTriangles()) return false;
    if (!triangles->HasNormals()) triangles->ComputeNormals();
    const gp_Trsf &transform = location.Transformation();
    const bool reversed = face.Orientation() == TopAbs_REVERSED;
    size_t base = mesh.points.size();
    if (base + triangles->NbNodes() > UINT32_MAX) return false;
    for (int i = 1; i <= triangles->NbNodes(); ++i) {
        mesh.points.push_back(triangles->Node(i).Transformed(transform));
        gp_Dir normal = triangles->Normal(i).Transformed(transform);
        if (reversed) normal.Reverse();
        mesh.normals.push_back({float(normal.X()), float(normal.Y()), float(normal.Z())});
    }
    for (int i = 1; i <= triangles->NbTriangles(); ++i) {
        int a, b, c;
        triangles->Triangle(i).Get(a, b, c);
        if (reversed != transform.IsNegative()) std::swap(b, c);
        mesh.indices.push_back(uint32_t(base + a - 1));
        mesh.indices.push_back(uint32_t(base + b - 1));
        mesh.indices.push_back(uint32_t(base + c - 1));
    }
    return true;
}

bool RepairAndMesh(const TopoDS_Shape &shape, double deflection, bool parallel, FaceMesh &mesh) {
    ShapeFix_Shape repair(shape);
    repair.Perform();
    auto fixed = repair.Shape();
    if (fixed.IsNull()) return false;
    BRepMesh_IncrementalMesh tessellation(fixed, deflection, false, 0.85, parallel);
    bool foundFace = false;
    for (TopExp_Explorer f(fixed, TopAbs_FACE); f.More(); f.Next()) {
        foundFace = true;
        const auto &part = TopoDS::Face(f.Current());
        if (AppendTriangles(part, mesh)) continue;
        if (BRep_Tool::Surface(part).IsNull()) return false;
        GProp_GProps properties;
        BRepGProp::SurfaceProperties(part, properties);
        mesh.omittedArea += std::abs(properties.Mass());
    }
    return foundFace;
}

bool TessellateFace(const TopoDS_Face &face, double deflection, FaceMesh &mesh) {
    BRepBuilderAPI_Copy copy(face, true, true);
    const auto &local = TopoDS::Face(copy.Shape());
    // AP242 faces can supply triangles without an underlying analytic surface.
    return AppendTriangles(local, mesh) || RepairAndMesh(local, deflection, false, mesh);
}

SCNGeometrySource *GeometrySource(const std::vector<Float3> &vectors, SCNGeometrySourceSemantic semantic) {
    NSData *data = [NSData dataWithBytes:vectors.data() length:vectors.size() * sizeof(Float3)];
    return [SCNGeometrySource geometrySourceWithData:data semantic:semantic vectorCount:vectors.size()
        floatComponents:YES componentsPerVector:3 bytesPerComponent:sizeof(float) dataOffset:0 dataStride:sizeof(Float3)];
}

SCNGeometry *Geometry(const std::vector<FaceMesh> &faces) {
    Bnd_Box bounds;
    size_t count = 0, indexCount = 0;
    double omittedArea = 0;
    for (const auto &face : faces) {
        count += face.points.size();
        indexCount += face.indices.size();
        omittedArea += face.omittedArea;
        for (const auto &p : face.points) bounds.Add(p);
    }
    if (count == 0 || count > UINT32_MAX || !indexCount) return nil;
    const gp_XYZ low = bounds.CornerMin().XYZ(), high = bounds.CornerMax().XYZ();
    const gp_XYZ center = (low + high) * 0.5, span = high - low;
    const double extent = std::max({span.X(), span.Y(), span.Z()});
    if (!std::isfinite(extent) || extent <= 0) return nil;
    // A trimmed sliver can collapse during preview tessellation. Bound the
    // combined missing area to 0.01% of a square spanning the visible model.
    if (!std::isfinite(omittedArea) || omittedArea > 0.0001 * extent * extent) return nil;

    std::vector<Float3> positions, normals;
    std::vector<uint32_t> indices;
    positions.reserve(count);
    normals.reserve(count);
    indices.reserve(indexCount);
    for (const auto &face : faces) {
        const auto base = uint32_t(positions.size());
        for (auto index : face.indices) indices.push_back(base + index);
        normals.insert(normals.end(), face.normals.begin(), face.normals.end());
        for (const auto &p : face.points) {
            const auto v = (p.XYZ() - center) / extent;
            positions.push_back({float(v.X()), float(v.Y()), float(v.Z())});
        }
    }
    NSData *indexData = [NSData dataWithBytes:indices.data() length:indices.size() * sizeof(uint32_t)];
    SCNGeometryElement *elements = [SCNGeometryElement geometryElementWithData:indexData
        primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:indices.size()/3 bytesPerIndex:sizeof(uint32_t)];
    return [SCNGeometry geometryWithSources:@[GeometrySource(positions, SCNGeometrySourceSemanticVertex),
        GeometrySource(normals, SCNGeometrySourceSemanticNormal)] elements:@[elements]];
}
}

extern "C" SCNGeometry *StepPreviewReadNativeGeometry(NSData *source) {
    try {
        std::istringstream stream(std::string(static_cast<const char *>(source.bytes), source.length));
        STEPControl_Reader reader;
        if (reader.ReadStream("model.step", stream) != IFSelect_RetDone) return nil;
        // Transfer assembly instances and units normally. Solid sewing and
        // sequential solid healing are unnecessary for a display-only mesh.
        reader.SetShapeProcessFlags(ShapeProcess::OperationsFlags{});
        if (!reader.TransferRoots()) return nil;
        const auto shape = reader.OneShape();
        std::vector<TopoDS_Face> faces;
        for (TopExp_Explorer f(shape, TopAbs_FACE); f.More(); f.Next()) faces.push_back(TopoDS::Face(f.Current()));
        if (faces.empty()) return nil;
        Bnd_Box bounds;
        BRepBndLib::Add(shape, bounds);
        // An untrimmed support surface can be infinite until face repair.
        // Its finite model bounds still give a useful tessellation tolerance.
        bounds = bounds.FinitePart();
        if (bounds.IsVoid()) return nil;
        const auto span = bounds.CornerMax().XYZ() - bounds.CornerMin().XYZ();
        const double deflection = std::max(Precision::Confusion(), 0.006 * std::max({span.X(), span.Y(), span.Z()}));
        std::vector<FaceMesh> meshes(faces.size());
        const TopoDS_Face *input = faces.data();
        FaceMesh *output = meshes.data();
        dispatch_apply(faces.size(), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(size_t i) {
            try {
                if (TessellateFace(input[i], deflection, output[i])) return;
            } catch (const Standard_Failure &) {
                // Report a failed import if a face cannot be repaired independently.
            } catch (const std::exception &) {
                // No C++ exception may propagate past the dispatch worker.
            }
            output[i].omittedArea = std::numeric_limits<double>::infinity();
        });
        if (SCNGeometry *geometry = Geometry(meshes)) return geometry;
        // Some trimming wires require the shared edges of their enclosing shell.
        meshes.clear();
        meshes.emplace_back();
        if (!RepairAndMesh(shape, deflection, true, meshes.front())) return nil;
        return Geometry(meshes);
    } catch (const Standard_Failure &) {
        return nil;
    } catch (const std::exception &) {
        return nil;
    }
}
