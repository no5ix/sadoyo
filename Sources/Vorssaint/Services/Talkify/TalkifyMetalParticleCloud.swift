// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import MetalKit
import SwiftUI

/// The animated palette-colored motes that orbit the Edge Glow origin. This stays
/// inside the existing Notch view; it never creates or owns a window.
struct TalkifyMetalParticleCloud: View {
    let progress: Float
    let center: CGPoint
    let palette: TalkifyHUDPalette

    static func warmUp() { TalkifyParticleRenderer.warmUp() }

    var body: some View {
        ParticleCloudSurface(progress: progress, center: center, palette: palette)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct ParticleCloudSurface: NSViewRepresentable {
    let progress: Float
    let center: CGPoint
    let palette: TalkifyHUDPalette

    func makeCoordinator() -> TalkifyParticleRenderer {
        TalkifyParticleRenderer()
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 30
        view.enableSetNeedsDisplay = false
        update(view, renderer: context.coordinator)
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        update(view, renderer: context.coordinator)
    }

    private func update(_ view: MTKView, renderer: TalkifyParticleRenderer) {
        renderer.progress = progress
        renderer.center = center
        renderer.applyPalette(palette)
        if progress <= 0 {
            if !view.isPaused {
                view.isPaused = true
                view.draw()
            }
        } else {
            view.isPaused = false
        }
    }
}

@MainActor
private final class TalkifyParticleRenderer: NSObject, MTKViewDelegate {
    private struct Particle {
        var color: SIMD4<Float>
        var radius: Float
        var lifespan: Float
        var position: SIMD2<Float>
        var velocity: SIMD2<Float>
    }

    private struct CloudInfo {
        var center: SIMD2<Float>
        var progress: Float
    }

    private static let particleCount = 32
    private static let sharedDevice = MTLCreateSystemDefaultDevice()
    private static let sharedPipeline: Pipeline? = sharedDevice.flatMap(makePipeline)
    private var appliedPalette = TalkifyHUDPalette.spectrum

    private struct Pipeline {
        let queue: MTLCommandQueue
        let clear: MTLComputePipelineState
        let draw: MTLComputePipelineState
        let particles: MTLBuffer
    }

    let device: MTLDevice?
    private let pipeline: Pipeline?
    var progress: Float = 0
    var center = CGPoint(x: 0.5, y: 0.5)

    static func warmUp() { _ = sharedPipeline }

    override init() {
        device = Self.sharedDevice
        pipeline = Self.sharedPipeline
        super.init()
    }

    nonisolated private static func makePipeline(device: MTLDevice) -> Pipeline? {
        guard
            let queue = device.makeCommandQueue(),
            let library = try? device.makeDefaultLibrary(bundle: .main),
            let clearFunction = library.makeFunction(name: "talkifyCleanParticles"),
            let drawFunction = library.makeFunction(name: "talkifyDrawParticles"),
            let clear = try? device.makeComputePipelineState(function: clearFunction),
            let draw = try? device.makeComputePipelineState(function: drawFunction)
        else { return nil }

        let colors = TalkifyHUDPalette.spectrum.particleColors
        let values = (0..<particleCount).map { index in
            Particle(
                color: colors[index % colors.count],
                radius: Float.random(in: 1.5..<3.8),
                lifespan: 0,
                position: .zero,
                velocity: SIMD2(Float.random(in: 0.8..<1.8), Float.random(in: 0.8..<1.8))
            )
        }
        guard let buffer = device.makeBuffer(
            bytes: values,
            length: MemoryLayout<Particle>.stride * particleCount
        ) else { return nil }
        return Pipeline(queue: queue, clear: clear, draw: draw, particles: buffer)
    }

    func applyPalette(_ palette: TalkifyHUDPalette) {
        guard palette != appliedPalette, let pipeline else { return }
        appliedPalette = palette
        let colors = palette.particleColors
        let particles = pipeline.particles.contents().bindMemory(to: Particle.self, capacity: Self.particleCount)
        for index in 0..<Self.particleCount {
            particles[index].color = colors[index % colors.count]
        }
    }

    func draw(in view: MTKView) {
        guard let pipeline,
              let drawable = view.currentDrawable,
              let command = pipeline.queue.makeCommandBuffer(),
              let encoder = command.makeComputeCommandEncoder() else { return }

        let texture = drawable.texture
        encoder.setTexture(texture, index: 0)
        encoder.setComputePipelineState(pipeline.clear)
        let width = pipeline.clear.threadExecutionWidth
        let height = max(1, pipeline.clear.maxTotalThreadsPerThreadgroup / width)
        encoder.dispatchThreads(
            MTLSize(width: texture.width, height: texture.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: height, depth: 1)
        )

        encoder.setComputePipelineState(pipeline.draw)
        encoder.setBuffer(pipeline.particles, offset: 0, index: 0)
        var info = CloudInfo(
            center: SIMD2(Float(center.x), Float(center.y)),
            progress: progress
        )
        encoder.setBytes(&info, length: MemoryLayout<CloudInfo>.stride, index: 1)
        encoder.dispatchThreads(
            MTLSize(width: Self.particleCount, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(
                width: pipeline.draw.threadExecutionWidth,
                height: 1,
                depth: 1
            )
        )
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}
