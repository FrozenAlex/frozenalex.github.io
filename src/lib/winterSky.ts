import shader from "../shaders/winter.wgsl?raw";

export function startSky(canvas: HTMLCanvasElement) {
  let frame = 0;
  let device: GPUDevice | undefined;
  let stopped = false;

  function stop() {
    stopped = true;
    cancelAnimationFrame(frame);
    canvas.hidden = true;
    device?.destroy();
    device = undefined;
  }

  async function init() {
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: "low-power" });
    if (!adapter || stopped) return;
    const gpu = await adapter.requestDevice();
    if (stopped) return gpu.destroy();
    device = gpu;
    gpu.lost.then(stop);
    gpu.addEventListener("uncapturederror", stop);
    const context = canvas.getContext("webgpu");
    if (!context) return stop();
    const format = navigator.gpu.getPreferredCanvasFormat();
    context.configure({ device: gpu, format, alphaMode: "premultiplied" });
    const module = gpu.createShaderModule({ code: shader });
    const blend: GPUBlendComponent = { srcFactor: "one", dstFactor: "one-minus-src-alpha" };
    const pipeline = await gpu.createRenderPipelineAsync({
      layout: "auto",
      vertex: { module, entryPoint: "vertex" },
      fragment: { module, entryPoint: "fragment", targets: [
        { format, blend: { color: blend, alpha: blend } },
      ] },
    });
    if (stopped) return;
    const params = new Float32Array(4);
    const buffer = gpu.createBuffer({ size: params.byteLength, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    const group = gpu.createBindGroup({
      layout: pipeline.getBindGroupLayout(0),
      entries: [{ binding: 0, resource: { buffer } }],
    });

    function draw(now: number) {
      const w = innerWidth, h = innerHeight;
      const scale = Math.min(devicePixelRatio, 1.5, 2048 / Math.max(w, h));
      const width = Math.max(1, Math.round(w * scale));
      const height = Math.max(1, Math.round(h * scale));
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
      }
      const snow = Math.min(360, Math.ceil(w * h / 4500));
      params.set([w, h, now / 1000, snow]);
      gpu.queue.writeBuffer(buffer, 0, params);
      const encoder = gpu.createCommandEncoder();
      const pass = encoder.beginRenderPass({ colorAttachments: [{
        view: context!.getCurrentTexture().createView(),
        loadOp: "clear", clearValue: [0, 0, 0, 0], storeOp: "store",
      }] });
      pass.setPipeline(pipeline);
      pass.setBindGroup(0, group);
      // Two overlapping launches, each with 96 sparks and 16 trail samples.
      pass.draw(6, snow + 2 * 96 * 16);
      pass.end();
      gpu.queue.submit([encoder.finish()]);
      canvas.hidden = false;
      frame = requestAnimationFrame(draw);
    }
    frame = requestAnimationFrame(draw);
  }

  init().catch(error => {
    console.warn("Using CSS winter effects", error);
    stop();
  });
  return stop;
}
