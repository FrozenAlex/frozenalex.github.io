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
    // Screen overlapping light trails without exceeding premultiplied alpha.
    const color: GPUBlendComponent = { srcFactor: "one", dstFactor: "one-minus-src" };
    const alpha: GPUBlendComponent = { srcFactor: "one", dstFactor: "one-minus-src-alpha" };
    const pipeline = await gpu.createRenderPipelineAsync({
      layout: "auto",
      vertex: { module, entryPoint: "vertex" },
      fragment: { module, entryPoint: "fragment", targets: [
        { format, blend: { color, alpha } },
      ] },
    });
    if (stopped) return;
    // Each side runs its own clock. Two slots per side let the previous
    // shell finish shedding embers while the next rocket is climbing.
    const minInterval = 2.6;
    const nextLaunch = [Math.random() * 0.95, Math.random() * 0.95];
    const shells: { side: number; start: number; serial: number; rise: number }[] = [];
    let serial = Math.floor(Math.random() * 448);
    const params = new Float32Array(4 + 4 * 4);
    const start = performance.now();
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
      const time = (now - start) / 1000;
      while (shells.length && time - shells[0].start >= 2 * minInterval) shells.shift();
      for (let side = 0; side < nextLaunch.length; side++) {
        if (time < nextLaunch[side]) continue;
        shells.push({ side, start: time, serial: ++serial, rise: 1.08 + Math.random() * 0.36 });
        // Schedule from now so returning to a backgrounded tab never queues a barrage.
        nextLaunch[side] = time + minInterval + Math.random() * 1.8;
      }
      params.set([w, h, time, snow]);
      for (let i = 0; i < shells.length; i++) {
        const shell = shells[i];
        const base = 4 + i * 4;
        params[base] = time - shell.start;
        params[base + 1] = shell.serial;
        params[base + 2] = shell.side;
        params[base + 3] = shell.rise;
      }
      gpu.queue.writeBuffer(buffer, 0, params);
      const encoder = gpu.createCommandEncoder();
      const pass = encoder.beginRenderPass({ colorAttachments: [{
        view: context!.getCurrentTexture().createView(),
        loadOp: "clear", clearValue: [0, 0, 0, 0], storeOp: "store",
      }] });
      pass.setPipeline(pipeline);
      pass.setBindGroup(0, group);
      // Each shell has a launch trail and 144 stars with 16 primitives each.
      pass.draw(6, snow + shells.length * (128 + 144 * 16));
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
