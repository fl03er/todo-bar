import MetalKit
import SwiftUI

/// The nebula behind the whole panel, centred: the same picture and motion as NebulaArt's icon, but large and with thousands
/// of particles, so the graphics chip draws it. `excited`: brighter, and the particles rush out. `asleep`: dim and still.
struct NebulaBackdrop: NSViewRepresentable {
    var excited: Bool
    var asleep: Bool
    @ObservedObject private var panel = PanelState.shared

    func makeNSView(context: Context) -> NebulaView { NebulaView() }
    func updateNSView(_ view: NebulaView, context: Context) {
        view.excited = excited
        view.asleep = asleep
        view.isPaused = !panel.open
    }
}

final class NebulaView: MTKView, MTKViewDelegate {
    var excited = false, asleep = false

    /// Must match `Scene` in the shader below.
    private struct Scene {
        var size = SIMD2<Float>.zero  // of the panel, in pixels
        var reach: Float = 0          // half the nebula's length, in pixels
        var point: Float = 0          // pixels per point
        var lean = SIMD2<Float>.zero  // which way the bulge leans
        var flow: Float = 0           // the particles' clock, in seconds
        var gain: Float = 1           // brightness
    }
    private static let particles = 2600
    private var queue: MTLCommandQueue?, picture: MTLTexture?, gas: MTLRenderPipelineState?, dust: MTLRenderPipelineState?
    private var last = CACurrentMediaTime(), flow = Double.random(in: 0..<600), sway = 0.0, rush = 0.0, wake = 1.0

    init() {
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
        guard let device, let url = Bundle.main.url(forResource: "nebula", withExtension: "png") else { return } // just the stars, then
        let library: MTLLibrary
        do { library = try device.makeLibrary(source: Self.shader, options: nil) } catch { NSLog("TodoBar: 성운 셰이더 오류: \(error)"); return }
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        layer?.isOpaque = false
        preferredFramesPerSecond = 30
        autoResizeDrawable = false
        func pipeline(_ name: String) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: name + "Vertex")
            d.fragmentFunction = library.makeFunction(name: name + "Color")
            let c = d.colorAttachments[0]!
            c.pixelFormat = colorPixelFormat
            c.isBlendingEnabled = true // colours come premultiplied
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        gas = pipeline("gas"); dust = pipeline("dust")
        queue = device.makeCommandQueue()
        picture = try? MTKTextureLoader(device: device).newTexture(URL: url, options: [.SRGB: false, .generateMipmaps: true])
        delegate = self
    }
    required init(coder: NSCoder) { fatalError() }
    override func layout() { // full Retina sharpness: left alone, it may stay at one pixel per point
        super.layout()
        let scale = window?.backingScaleFactor ?? 2
        layer?.contentsScale = scale
        drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsLayout = true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil } // clicks belong to the panel

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        // Its own clock: it speeds up, dims and wakes smoothly, and goes on where it was when the panel opens again.
        let now = CACurrentMediaTime(), dt = min(0.1, now - last), ease = min(1, dt * 4)
        last = now
        rush += ((excited ? 1 : 0) - rush) * ease
        wake += ((asleep ? 0 : 1) - wake) * ease
        flow += dt * wake * (1 + 6 * rush)
        sway += dt * wake

        guard let gas, let dust, let picture, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue?.makeCommandBuffer(), let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var s = Scene()
        s.size = SIMD2(Float(drawableSize.width), Float(drawableSize.height))
        s.point = s.size.x / Float(max(1, bounds.width))
        s.reach = s.size.x * 0.32 // all of it fits, with room around for what flies out
        s.lean = SIMD2(Float(0.18 * sin(sway * 2 * .pi / 11)), Float(0.11 * sin(sway * 2 * .pi / 17 + 1)))
        s.flow = Float(flow.truncatingRemainder(dividingBy: 100_000))
        s.gain = Float((0.40 + 0.75 * wake) * (1 + 0.35 * rush))
        enc.setVertexBytes(&s, length: MemoryLayout<Scene>.stride, index: 0)
        enc.setFragmentBytes(&s, length: MemoryLayout<Scene>.stride, index: 0)
        enc.setVertexTexture(picture, index: 0)
        enc.setFragmentTexture(picture, index: 0)
        enc.setRenderPipelineState(gas)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.setRenderPipelineState(dust)
        enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: Self.particles)
        enc.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    // Lengths are in units of `reach`, measured from the nebula's middle, y down; the picture is 1 / 0.433 of them wide.
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Scene { float2 size; float reach; float point; float2 lean; float flow; float gain; };
    constant float2 picture = float2(1, 784.0 / 924.0) / 0.433;
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);

    // The bulge: 1 in the middle, 0 at the edge.
    static float height(float2 p) {
        float2 q = float2(p.x * 0.848 - p.y * 0.530, (p.x * 0.530 + p.y * 0.848) / 0.74);
        return max(0.0, 1 - dot(q, q));
    }
    static float4 place(float2 p, constant Scene &s) { return float4(p * s.reach * 2 / s.size * float2(1, -1), 0, 1); }

    struct Gas { float4 position [[position]]; float2 p; };
    vertex Gas gasVertex(uint i [[vertex_id]], constant Scene &s [[buffer(0)]]) {
        Gas o;
        o.p = (float2(i & 1, i >> 1) - 0.5) * picture;
        o.position = place(o.p, s);
        return o;
    }
    fragment float4 gasColor(Gas in [[stage_in]], constant Scene &s [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
        float4 c = art.sample(smooth, (in.p - s.lean * height(in.p)) / picture + 0.5);
        c.rgb *= c.a;
        // White text lies on it: hold back the brightest parts, keep the colours.
        float top = max(c.r, max(c.g, c.b));
        c.rgb *= s.gain * (1 - 0.35 * top);
        return c;
    }

    static float rand(uint n, uint lap, uint salt) {
        uint x = n * 73856093u ^ lap * 19349663u ^ salt * 83492791u;
        x = (x ^ x >> 16) * 0x7feb352du; x = (x ^ x >> 15) * 0x846ca68bu;
        return float((x ^ x >> 16) >> 8) / 16777216.0;
    }

    struct Dust { float4 position [[position]]; float size [[point_size]]; float width; float3 color; float light; };
    // Each is born somewhere in the nebula, drifts outward while curling a little, and fades. One in three flies far out of it.
    vertex Dust dustVertex(uint n [[vertex_id]], constant Scene &s [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
        float life = 8 + 10 * rand(n, 0, 0), age = s.flow / life + rand(n, 0, 1), f = fract(age);
        uint lap = uint(age);
        bool leaves = n % 3 == 0;
        float q = rand(n, lap, 2);
        float from = leaves ? 0.70 + 0.24 * q : sqrt(q) * 0.84, d = from + (leaves ? 0.85 : 0.28) * f * (1.6 - 0.6 * f);
        float angle = rand(n, lap, 3) * 2 * M_PI_F + 0.5 * f, across = sin(angle) * 0.78;
        float2 way = float2(cos(angle) * 0.848 + across * 0.530, across * 0.848 - cos(angle) * 0.530);
        float2 p = way * d;
        float3 c = art.sample(smooth, way * min(d, 0.86) / picture + 0.5, level(1)).rgb; // the colour of the gas it came from
        c /= max(max(c.r, c.g), max(c.b, 0.05));
        p += s.lean * height(p) * (0.6 + rand(n, lap, 4)); // its own depth: near ones slide more than the picture

        Dust o;
        o.position = place(p, s);
        o.color = mix(c, float3(1), leaves ? 0.25 : 0.55);
        float big = pow(rand(n, lap, 6), 6.0);
        o.size = o.width = s.point * (0.8 + 1.1 * big) + 1; // point_size itself does not reach dustColor
        o.light = sin(f * M_PI_F) * (0.15 + 0.85 * pow(rand(n, lap, 5), leaves ? 1.5 : 3.0)) * min(1.0, s.gain + 0.15);
        return o;
    }
    fragment float4 dustColor(Dust in [[stage_in]], float2 at [[point_coord]]) {
        float a = in.light * saturate((0.5 - distance(at, float2(0.5))) * in.width); // a dot with a one-pixel soft rim
        return float4(in.color * a, a);
    }
    """
}
