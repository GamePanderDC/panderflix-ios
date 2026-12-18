import UIKit
import AVFoundation
import Metal
import MetalKit
import CoreVideo

final class MetalEnhancerView: MTKView, MTKViewDelegate {
    private let commandQueue: MTLCommandQueue?
    private let pipelineState: MTLRenderPipelineState?
    private var textureCache: CVMetalTextureCache?
    private var lastCvTexture: CVMetalTexture?
    private var lastTexture: MTLTexture?
    private var frameCounter: Int = 0

    private weak var observedItem: AVPlayerItem?
    private var videoOutput: AVPlayerItemVideoOutput?

    var aiMode: String = "off" // "off" | "anime4k" | "kino"
    var videoGravity: AVLayerVideoGravity = .resizeAspect
    var lastFrameSize: CGSize = .zero
    var onAmbientColors: ((UIColor, UIColor, UIColor, UIColor) -> Void)?
    private var ambientFrameCounter: Int = 0

    private struct ShaderUniforms {
        var mode: Int32
        var texelX: Float
        var texelY: Float
        var scaleX: Float
        var scaleY: Float
        var pad0: Float = 0
        var pad1: Float = 0
        var pad2: Float = 0
    }

    static func create(frame: CGRect) -> MetalEnhancerView? {
        guard let dev = MTLCreateSystemDefaultDevice() else { return nil }
        let v = MetalEnhancerView(frame: frame, device: dev)
        return (v.commandQueue != nil && v.pipelineState != nil) ? v : nil
    }

    override init(frame frameRect: CGRect, device: MTLDevice?) {
        let dev = device ?? MTLCreateSystemDefaultDevice()
        self.commandQueue = dev?.makeCommandQueue()

        let libSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct Uniforms {
            int mode;
            float texelX;
            float texelY;
            float scaleX;
            float scaleY;
            float pad0;
            float pad1;
            float pad2;
        };

        struct VertexOut {
            float4 position [[position]];
            float2 uv;
        };

        vertex VertexOut pfVertexMain(uint vid [[vertex_id]], constant Uniforms &u [[buffer(0)]]) {
            const float2 positions[4] = {
                float2(-1.0, -1.0),
                float2( 1.0, -1.0),
                float2(-1.0,  1.0),
                float2( 1.0,  1.0)
            };
            const float2 uvs[4] = {
                float2(0.0, 1.0),
                float2(1.0, 1.0),
                float2(0.0, 0.0),
                float2(1.0, 0.0)
            };
            VertexOut out;
            out.position = float4(positions[vid].x * u.scaleX, positions[vid].y * u.scaleY, 0.0, 1.0);
            out.uv = uvs[vid];
            return out;
        }

        static inline float pfLuma(float3 c) {
            return dot(c, float3(0.2126, 0.7152, 0.0722));
        }

        fragment float4 pfFragmentMain(VertexOut in [[stage_in]],
                                       texture2d<float> tex [[texture(0)]],
                                       constant Uniforms &u [[buffer(0)]]) {
            constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
            float4 center = tex.sample(s, in.uv);
            if (u.mode == 0) {
                return center;
            }

            // Subpixel Catmull-style soft reconstruction for crisp Retina drawable super-sampling
            float2 texSize = float2(1.0 / max(u.texelX, 1e-5), 1.0 / max(u.texelY, 1e-5));
            float2 p = in.uv * texSize;
            float2 f = fract(p);
            float2 dx = float2(u.texelX, 0.0);
            float2 dy = float2(0.0, u.texelY);
            float3 n = tex.sample(s, in.uv - dy).rgb;
            float3 s1 = tex.sample(s, in.uv + dy).rgb;
            float3 w = tex.sample(s, in.uv - dx).rgb;
            float3 e = tex.sample(s, in.uv + dx).rgb;
            float3 ringAvg = (n + s1 + w + e) * 0.25;
            float3 c = mix(center.rgb, ringAvg, -0.18 * (0.25 + length(f - 0.5) * 0.5));
            c = clamp(c, 0.0, 1.0);

            if (u.mode == 1) {
                // Anime4K: dark-line thinning + directional edge restoration + clean saturation
                float3 nw = tex.sample(s, in.uv - dx - dy).rgb;
                float3 ne = tex.sample(s, in.uv + dx - dy).rgb;
                float3 sw = tex.sample(s, in.uv - dx + dy).rgb;
                float3 se = tex.sample(s, in.uv + dx + dy).rgb;

                float lc = pfLuma(c);
                float ln = pfLuma(n), ls = pfLuma(s1), lw = pfLuma(w), le = pfLuma(e);
                float lmin = min(lc, min(min(ln, ls), min(lw, le)));
                float lmax = max(lc, max(max(ln, ls), max(lw, le)));
                float avg = (ln + ls + lw + le) * 0.175 + (pfLuma(nw) + pfLuma(ne) + pfLuma(sw) + pfLuma(se)) * 0.075;

                float sharp = clamp((lc - avg) * 1.55, -0.24, 0.24);
                float edge = lmax - lmin;
                float linePull = -smoothstep(0.08, 0.45, edge) * 0.06 * (lc - lmin);

                float3 rgb = c + float3(sharp + linePull);
                float y = pfLuma(rgb);
                rgb = mix(float3(y), rgb, 1.09);
                return float4(clamp(rgb, 0.0, 1.0), center.a);
            }

            // Kino+: Subpixel Contrast-Adaptive Sharpening + film micro-contrast
            float3 mn = min(c, min(min(n, s1), min(w, e)));
            float3 mx = max(c, max(max(n, s1), max(w, e)));
            float3 amp = clamp(min(mn, 1.0 - mx) / max(mx, float3(0.001)), 0.0, 1.0);
            float weight = -0.17 * sqrt(pfLuma(amp));
            float3 sharpened = (c + (n + s1 + w + e) * weight) / max(1.0 + 4.0 * weight, 0.001);
            float3 delta = clamp(sharpened - c, -0.18, 0.18);
            float3 outRgb = c + delta;
            float outY = pfLuma(outRgb);
            outRgb = mix(float3(outY), outRgb, 1.07);
            return float4(clamp(outRgb, 0.0, 1.0), center.a);
        }
        """

        if let dev,
           let library = try? dev.makeLibrary(source: libSource, options: nil),
           let vFunc = library.makeFunction(name: "pfVertexMain"),
           let fFunc = library.makeFunction(name: "pfFragmentMain") {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vFunc
            desc.fragmentFunction = fFunc
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            self.pipelineState = try? dev.makeRenderPipelineState(descriptor: desc)
        } else {
            self.pipelineState = nil
        }

        super.init(frame: frameRect, device: dev)
        self.colorPixelFormat = .bgra8Unorm
        self.clearColor = MTLClearColorMake(0, 0, 0, 0)
        self.framebufferOnly = true
        self.preferredFramesPerSecond = 60
        self.isOpaque = false
        self.layer.isOpaque = false
        self.backgroundColor = .clear
        self.delegate = self

        if let dev {
            var cache: CVMetalTextureCache?
            CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, dev, nil, &cache)
            self.textureCache = cache
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let prev = observedItem, let out = videoOutput {
            prev.remove(out)
        }
        lastCvTexture = nil
        lastTexture = nil
        if let cache = textureCache {
            CVMetalTextureCacheFlush(cache, 0)
        }
    }

    func attach(to item: AVPlayerItem?) {
        if observedItem === item { return }
        if let prev = observedItem, let out = videoOutput {
            prev.remove(out)
        }
        observedItem = item
        lastCvTexture = nil
        lastTexture = nil
        lastFrameSize = .zero
        frameCounter = 0
        if let cache = textureCache {
            CVMetalTextureCacheFlush(cache, 0)
        }
        guard let item else {
            videoOutput = nil
            return
        }
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        let out = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
        item.add(out)
        videoOutput = out
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pso = pipelineState,
              let q = commandQueue,
              let cache = textureCache,
              let passDesc = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else {
            return
        }

        if let out = videoOutput {
            let itemTime = out.itemTime(forHostTime: CACurrentMediaTime())
            if itemTime.isValid, out.hasNewPixelBuffer(forItemTime: itemTime),
               let pb = out.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) {
                let w = CVPixelBufferGetWidth(pb)
                let h = CVPixelBufferGetHeight(pb)
                var cvTex: CVMetalTexture?
                let status = CVMetalTextureCacheCreateTextureFromImage(
                    kCFAllocatorDefault,
                    cache,
                    pb,
                    nil,
                    .bgra8Unorm,
                    w,
                    h,
                    0,
                    &cvTex
                )
                if status == kCVReturnSuccess, let cvTex, let tex = CVMetalTextureGetTexture(cvTex) {
                    lastCvTexture = cvTex
                    lastTexture = tex
                    lastFrameSize = CGSize(width: w, height: h)
                    frameCounter += 1
                    if frameCounter >= 120 {
                        frameCounter = 0
                        CVMetalTextureCacheFlush(cache, 0)
                    }
                    ambientFrameCounter += 1
                    if ambientFrameCounter >= 20, let cb = onAmbientColors {
                        ambientFrameCounter = 0
                        sampleAmbientQuadrants(pb: pb, width: w, height: h, callback: cb)
                    }
                }
            }
        }

        guard let tex = lastTexture,
              let cmd = q.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: passDesc) else {
            return
        }

        let viewAspect = max(bounds.width, 1) / max(bounds.height, 1)
        let vidAspect = (lastFrameSize.height > 0) ? (lastFrameSize.width / lastFrameSize.height) : viewAspect
        var scaleX: Float = 1.0
        var scaleY: Float = 1.0
        if videoGravity == .resizeAspectFill {
            if vidAspect > viewAspect {
                scaleX = Float(vidAspect / viewAspect)
            } else {
                scaleY = Float(viewAspect / vidAspect)
            }
        } else {
            if vidAspect > viewAspect {
                scaleY = Float(viewAspect / vidAspect)
            } else {
                scaleX = Float(vidAspect / viewAspect)
            }
        }

        let modeInt: Int32 = aiMode == "anime4k" ? 1 : (aiMode == "kino" ? 2 : 0)
        var uniforms = ShaderUniforms(
            mode: modeInt,
            texelX: Float(1.0 / max(Double(tex.width), 1.0)),
            texelY: Float(1.0 / max(Double(tex.height), 1.0)),
            scaleX: scaleX,
            scaleY: scaleY
        )

        enc.setRenderPipelineState(pso)
        enc.setVertexBytes(&uniforms, length: MemoryLayout<ShaderUniforms>.stride, index: 0)
        enc.setFragmentBytes(&uniforms, length: MemoryLayout<ShaderUniforms>.stride, index: 0)
        enc.setFragmentTexture(tex, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    private func sampleAmbientQuadrants(
        pb: CVPixelBuffer,
        width: Int,
        height: Int,
        callback: @escaping (UIColor, UIColor, UIColor, UIColor) -> Void
    ) {
        guard width >= 16, height >= 16,
              CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess else {
            return
        }
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return }
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        guard bpr >= width * 4 else { return }
        let ptr = base.assumingMemoryBound(to: UInt8.self)

        func avgColor(x0: Int, x1: Int, y0: Int, y1: Int) -> UIColor {
            let xs = [x0, (x0 + x1) / 2, x1]
            let ys = [y0, (y0 + y1) / 2, y1]
            var sr: CGFloat = 0
            var sg: CGFloat = 0
            var sb: CGFloat = 0
            var cnt: CGFloat = 0
            for yy in ys {
                let cy = max(0, min(height - 1, yy))
                let rowOff = cy * bpr
                for xx in xs {
                    let cx = max(0, min(width - 1, xx))
                    let off = rowOff + cx * 4
                    sb += CGFloat(ptr[off]) / 255.0
                    sg += CGFloat(ptr[off + 1]) / 255.0
                    sr += CGFloat(ptr[off + 2]) / 255.0
                    cnt += 1
                }
            }
            guard cnt > 0 else { return .clear }
            let r = sr / cnt
            let g = sg / cnt
            let b = sb / cnt
            let mx = max(r, max(g, b))
            let mn = min(r, min(g, b))
            let mid = (mx + mn) * 0.5
            let satBoost: CGFloat = 1.45
            let lift: CGFloat = 0.06
            let nr = min(1.0, max(0.0, mid + (r - mid) * satBoost + lift))
            let ng = min(1.0, max(0.0, mid + (g - mid) * satBoost + lift))
            let nb = min(1.0, max(0.0, mid + (b - mid) * satBoost + lift))
            return UIColor(red: nr, green: ng, blue: nb, alpha: 1.0)
        }

        let lx0 = width / 10, lx1 = (width * 4) / 10
        let rx0 = (width * 6) / 10, rx1 = (width * 9) / 10
        let ty0 = height / 10, ty1 = (height * 4) / 10
        let by0 = (height * 6) / 10, by1 = (height * 9) / 10

        let cTL = avgColor(x0: lx0, x1: lx1, y0: ty0, y1: ty1)
        let cTR = avgColor(x0: rx0, x1: rx1, y0: ty0, y1: ty1)
        let cBL = avgColor(x0: lx0, x1: lx1, y0: by0, y1: by1)
        let cBR = avgColor(x0: rx0, x1: rx1, y0: by0, y1: by1)
        DispatchQueue.main.async {
            callback(cTL, cTR, cBL, cBR)
        }
    }
}
