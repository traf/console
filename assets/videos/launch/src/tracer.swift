import AppKit
import Metal
import MetalPerformanceShaders
import SceneKit
import simd

/// One instant: where the camera is, how far the lid is open, and how the room is lit.
struct Pose {
    var cam = Cam(), open = 108.0, aperture = 0.0, focus: V3?, boost = 1.6, room = 1.0, seam = 0.0, keys = 1.0, exposure = 1.0, fill = 1.0
}
struct Uniforms { var pos, right, up, fwd, misc, extra: SIMD4<Float>; var lid, lidInv: simd_float4x4 }
struct Lamp { var c, u, v, e: SIMD4<Float> }

final class Tracer {
    let device = MTLCreateSystemDefaultDevice()!, queue: MTLCommandQueue, tight: SCNRenderer, loose: SCNRenderer, desk: Desk
    let trace, settle, smoothing, combine, develop: MTLComputePipelineState, normals, mats, first: MTLBuffer; var solids: [MTLAccelerationStructure] = []
    let full, close, fullMS, closeMS, deck, sum, lit, tone, face, mean, spare, near, wide, out: MTLTexture
    /// A draft is half the size each way.
    static let scale = CommandLine.arguments.contains("draft") ? 0.5 : 1, w = Int(W * scale), h = Int(H * scale)

    init(_ desk: Desk) {
        self.desk = desk; let dev = device, q = dev.makeCommandQueue()!; queue = q; // One renderer and camera each for the close and whole views, since both are drawn in the same pass.
        let eye = { (x: Double, y: Double, half: Double) -> SCNRenderer in
            let r = SCNRenderer(device: dev, options: nil), n = SCNNode(), c = SCNCamera(); c.usesOrthographicProjection = true; c.orthographicScale = half; c.zNear = 1; c.zFar = 2000; n.camera = c; n.position = SCNVector3(x, y, 1000)
            desk.scene.rootNode.addChildNode(n); r.scene = desk.scene; r.pointOfView = n; r.autoenablesDefaultLighting = false; return r }
        tight = eye(-82, -30, 320); loose = eye(-518, -201, 491)
        let lib = try! dev.makeLibrary(source: String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "trace.metal"), encoding: .utf8), options: nil), pipe = { (n: String) in try! dev.makeComputePipelineState(function: lib.makeFunction(name: n)!) }
        trace = pipe("trace"); settle = pipe("settle"); smoothing = pipe("smooth"); combine = pipe("combine"); develop = pipe("develop")
        let make = { (w: Int, h: Int, f: MTLPixelFormat, mips: Bool, samples: Int) -> MTLTexture in
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: mips); d.usage = [.shaderRead, .shaderWrite, .renderTarget]; if f == .bgra8Unorm_srgb { d.usage = [.shaderRead, .renderTarget] }; d.storageMode = .private
            if samples > 1 { d.textureType = .type2DMultisample; d.sampleCount = samples; d.usage = .renderTarget }; if f == .bgra8Unorm { d.storageMode = .shared }; return dev.makeTexture(descriptor: d)!
        }
        full = make(4096, 2660, .bgra8Unorm_srgb, true, 1); close = make(4096, 4096, .bgra8Unorm_srgb, true, 1); fullMS = make(4096, 2660, .bgra8Unorm_srgb, false, 4); closeMS = make(4096, 4096, .bgra8Unorm_srgb, false, 4)
        sum = make(Tracer.w, Tracer.h, .rgba32Float, false, 1); lit = make(Tracer.w, Tracer.h, .rgba32Float, false, 1); tone = make(Tracer.w, Tracer.h, .rgba32Float, false, 1); face = make(Tracer.w, Tracer.h, .rgba32Float, false, 1); mean = make(Tracer.w, Tracer.h, .rgba16Float, false, 1); spare = make(Tracer.w, Tracer.h, .rgba16Float, false, 1); near = make(Tracer.w, Tracer.h, .rgba16Float, false, 1); wide = make(Tracer.w, Tracer.h, .rgba16Float, false, 1); out = make(Tracer.w, Tracer.h, .bgra8Unorm, false, 1)
        deck = try! MTKLoader.texture(Laptop.deck, dev, q)
        let meshes = Laptop.build(); let packed = { (v: [V3]) in v.flatMap { [$0.x, $0.y, $0.z] } }
        let n = packed(meshes.flatMap(\.nrm)), m = meshes.flatMap(\.mat); normals = dev.makeBuffer(bytes: n, length: n.count * 4)!; mats = dev.makeBuffer(bytes: m, length: m.count)!
        var at: UInt32 = 0; let starts = meshes.map { m -> UInt32 in defer { at += UInt32(m.mat.count) }; return at }; first = dev.makeBuffer(bytes: starts, length: starts.count * 4)!
        for mesh in meshes {
            let p = packed(mesh.pos), g = MTLAccelerationStructureTriangleGeometryDescriptor(); g.vertexBuffer = dev.makeBuffer(bytes: p, length: p.count * 4)!; g.vertexStride = 12; g.vertexFormat = .float3; g.triangleCount = mesh.mat.count; g.opaque = true
            let d = MTLPrimitiveAccelerationStructureDescriptor(); d.geometryDescriptors = [g]; solids.append(Tracer.build(dev, q, d))
        }
    }
    private static func build(_ dev: MTLDevice, _ q: MTLCommandQueue, _ d: MTLAccelerationStructureDescriptor) -> MTLAccelerationStructure {
        let s = dev.accelerationStructureSizes(descriptor: d), a = dev.makeAccelerationStructure(size: s.accelerationStructureSize)!, b = q.makeCommandBuffer()!, e = b.makeAccelerationStructureCommandEncoder()!
        e.build(accelerationStructure: a, descriptor: d, scratchBuffer: dev.makeBuffer(length: max(16, s.buildScratchBufferSize), options: .storageModePrivate)!, scratchBufferOffset: 0); e.endEncoding(); b.commit(); b.waitUntilCompleted(); return a
    }
    private func draw(_ b: MTLCommandBuffer, _ renderer: SCNRenderer, _ ms: MTLTexture, _ to: MTLTexture) {
        let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = ms; p.colorAttachments[0].resolveTexture = to; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .multisampleResolve; p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        renderer.render(atTime: 0, viewport: CGRect(x: 0, y: 0, width: to.width, height: to.height), commandBuffer: b, passDescriptor: p); let e = b.makeBlitCommandEncoder()!; e.generateMipmaps(for: to); e.endEncoding()
    }
    /// Lights for a pose: studio panels, the display itself, and what escapes the closed lid.
    private func lamps(_ p: Pose) -> [Lamp] {
        let panel = { (c: V3, at: V3, hw: Float, hh: Float, rgb: V3, power: Double) -> Lamp in
            let n = simd_normalize(at - c), u = simd_normalize(simd_cross(abs(n.y) > 0.98 ? V3(0, 0, -1) : V3(0, 1, 0), n)), v = simd_cross(n, u); return Lamp(c: SIMD4(c, 0), u: SIMD4(u * hw, 0), v: SIMD4(v * hh, 0), e: SIMD4(rgb * Float(power), 0)) }
        let r = p.room, l = Laptop.lidMatrix(p.open), dir = { (v: V3) in let q = l * SIMD4(v, 0); return SIMD4(q.x, q.y, q.z, 0) }, mid = l * SIMD4(0, -0.03, Laptop.z0 + 982 * Laptop.k / 2, 1)
        var out = [
            panel(V3(-6, 46, -44), V3(0, 1, 0), 34, 2.6, V3(0.94, 0.97, 1.04), 5.2 * r), panel(V3(-62, 26, 6), V3(0, 2, 0), 5, 26, V3(0.96, 0.98, 1.03), 1.9 * r), panel(V3(52, 40, 30), V3(0, 2, 0), 24, 3, V3(1.03, 1, 0.96), 0.9 * r * p.fill),
            Lamp(c: mid, u: dir(V3(15.1, 0, 0)), v: dir(V3(0, 0, 982 * Laptop.k / 2)), e: SIMD4(1, 1, 1, 2)),
        ]
        if p.seam > 0.001 {
            let y = Laptop.top + 0.045, e = SIMD4<Float>(V3(0.9, 0.95, 1.06) * Float(11 * p.seam), 1), h: Float = 0.026
            // Along the front, around both corners and back along the sides, just inside the edge.
            let strip = { (a: SIMD2<Float>, b: SIMD2<Float>) in let m = (a + b) / 2, d = (b - a) / 2; out.append(Lamp(c: SIMD4(m.x, y, m.y, 0), u: SIMD4(d.x, 0, d.y, 0), v: SIMD4(0, h, 0, 0), e: e)) }
            let hw = Laptop.w / 2 - 0.16, hd = Laptop.d / 2 - 0.16, r: Float = 1.1, arc = (0...4).map { Float($0) / 4 * .pi / 2 }
            strip([-hw, -hd + 2], [-hw, hd - r]); strip([-hw + r, hd], [hw - r, hd]); strip([hw, hd - r], [hw, -hd + 2])
            for k in 0..<4 { let at = { (q: Float) in SIMD2(hw - r + r * sin(q), hd - r + r * cos(q)) }; strip(at(arc[k]), at(arc[k + 1])); let m = { (q: Float) in SIMD2(-hw + r - r * sin(q), hd - r + r * cos(q)) }; strip(m(arc[k + 1]), m(arc[k])) }
        }
        // Brighter lamps are sampled more often.
        let power = out.map { l -> Float in l.e.w > 1.5 ? (p.open < 1 ? 0.05 : 0.34) : sqrt(simd_length(SIMD3(l.e.x, l.e.y, l.e.z)) * simd_length(l.u) * simd_length(l.v)) }, screen = power[3], others = power.reduce(0, +) - screen
        for i in out.indices { out[i].c.w = i == 3 && others < 1e-5 ? 1 : i == 3 ? screen : power[i] / max(1e-6, others) * (1 - screen) }
        return out
    }

    /// One frame, averaged over `subs` instants of an open shutter.
    func frame(_ n: Int, subs: Int, samples: Int, pose: (Double) -> Pose) -> Pose {
        var last = Pose()
        for s in 0..<subs { autoreleasepool {
            let b = queue.makeCommandBuffer()!; if s == 0 { let c = MTLRenderPassDescriptor(); for (i, t) in [sum, lit, tone, face].enumerated() { c.colorAttachments[i].texture = t; c.colorAttachments[i].loadAction = .clear; c.colorAttachments[i].storeAction = .store; c.colorAttachments[i].clearColor = MTLClearColorMake(0, 0, 0, 0) }; b.makeRenderCommandEncoder(descriptor: c)!.endEncoding() }
            SCNTransaction.begin(); SCNTransaction.disableActions = true; let p = pose(Double(s) / Double(subs)); last = p; SCNTransaction.commit(); SCNTransaction.flush()
            // The display changes slower than the camera moves, so a few drawings of it are enough.
            if s % max(1, subs / 4) == 0 { draw(b, tight, closeMS, close); draw(b, loose, fullMS, full) }
            let lid = Laptop.lidMatrix(p.open), i = device.makeBuffer(length: 3 * MemoryLayout<MTLAccelerationStructureInstanceDescriptor>.stride)!, at = i.contents().bindMemory(to: MTLAccelerationStructureInstanceDescriptor.self, capacity: 3)
            for k in 0..<3 { let m = k == 1 ? lid : matrix_identity_float4x4, c = { (v: SIMD4<Float>) in MTLPackedFloat3Make(v.x, v.y, v.z) }; at[k] = MTLAccelerationStructureInstanceDescriptor(transformationMatrix: MTLPackedFloat4x3(columns: (c(m.columns.0), c(m.columns.1), c(m.columns.2), c(m.columns.3))), options: .opaque, mask: 0xFF, intersectionFunctionTableOffset: 0, accelerationStructureIndex: UInt32(k)) }
            let d = MTLInstanceAccelerationStructureDescriptor(); d.instancedAccelerationStructures = solids; d.instanceCount = 3; d.instanceDescriptorBuffer = i; let z = device.accelerationStructureSizes(descriptor: d), world = device.makeAccelerationStructure(size: z.accelerationStructureSize)!, a = b.makeAccelerationStructureCommandEncoder()!
            a.build(accelerationStructure: world, descriptor: d, scratchBuffer: device.makeBuffer(length: z.buildScratchBufferSize, options: .storageModePrivate)!, scratchBufferOffset: 0); a.endEncoding()
            let q = p.cam.rotation, tan = Float(Darwin.tan(Cam.fov * .pi / 360)), focus = p.focus.map { simd_dot($0 - p.cam.position, q.act([0, 0, -1])) } ?? Float(p.cam.dist), lamps = lamps(p)
            var u = Uniforms(pos: SIMD4(p.cam.position, tan), right: SIMD4(q.act([1, 0, 0]), Float(W / H)), up: SIMD4(q.act([0, 1, 0]), Float(p.aperture)), fwd: SIMD4(q.act([0, 0, -1]), focus), misc: SIMD4(Float(n * 64 + s), Float(samples), Float(p.boost), 2 * tan / Float(H)), extra: SIMD4(Float(lamps.count), Float(p.room), Float(p.keys), 0), lid: lid, lidInv: lid.inverse)
            let e = b.makeComputeCommandEncoder()!; e.setComputePipelineState(trace); e.setTextures([sum, full, close, deck, lit, tone, face], range: 0..<7); e.setBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0); e.setBytes(lamps, length: lamps.count * MemoryLayout<Lamp>.stride, index: 1); e.setBuffers([normals, mats, first], offsets: [0, 0, 0], range: 2..<5); e.setAccelerationStructure(world, bufferIndex: 5)
            for x in solids { e.useResource(x, usage: .read) }; go(e, trace); e.endEncoding(); b.commit(); if s == subs - 1 || s % 4 == 3 { b.waitUntilCompleted() }
        } }
        let b = queue.makeCommandBuffer()!, e = b.makeComputeCommandEncoder()!; e.setComputePipelineState(settle); e.setTextures([sum, tone, face, lit, spare], range: 0..<5); go(e, settle); var from = spare, to = mean
        for i in 0..<5 { var k = SIMD4<Int32>(1 << i, Int32(i + 1), 0, 0); e.setComputePipelineState(smoothing); e.setTextures([from, face, to], range: 0..<3); e.setBytes(&k, length: 16, index: 0); go(e, smoothing); swap(&from, &to) }
        e.setComputePipelineState(combine); e.setTextures([from, tone, lit, to], range: 0..<4); go(e, combine); let mean = to; e.endEncoding()
        for (t, sigma) in [(near, Float(5 * Tracer.scale)), (wide, Float(48 * Tracer.scale))] { let g = MPSImageGaussianBlur(device: device, sigma: sigma); g.edgeMode = .clamp; g.encode(commandBuffer: b, sourceTexture: mean, destinationTexture: t) }
        let f = b.makeComputeCommandEncoder()!; var k = SIMD4<Float>(Float(last.exposure), Float(n % 997), 0, 0); f.setComputePipelineState(develop); f.setTextures([mean, near, wide, out], range: 0..<4); f.setBytes(&k, length: 16, index: 0); go(f, develop); f.endEncoding(); b.commit(); b.waitUntilCompleted()
        return last
    }
    private func go(_ e: MTLComputeCommandEncoder, _ p: MTLComputePipelineState) { e.dispatchThreads(MTLSize(width: Tracer.w, height: Tracer.h, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)) }
    /// The finished frame into a drawing context of the same size.
    func copy(to c: CGContext) { out.getBytes(c.data!, bytesPerRow: c.bytesPerRow, from: MTLRegionMake2D(0, 0, Tracer.w, Tracer.h), mipmapLevel: 0) }
}

enum MTKLoader {
    static func texture(_ i: CGImage, _ dev: MTLDevice, _ q: MTLCommandQueue) throws -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: i.width, height: i.height, mipmapped: true); d.usage = [.shaderRead, .renderTarget]; let t = dev.makeTexture(descriptor: d)!
        let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
        t.replace(region: MTLRegionMake2D(0, 0, i.width, i.height), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: i.width * 4); let b = q.makeCommandBuffer()!, e = b.makeBlitCommandEncoder()!; e.generateMipmaps(for: t); e.endEncoding(); b.commit(); b.waitUntilCompleted(); return t
    }
}
