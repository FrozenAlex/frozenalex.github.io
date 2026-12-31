struct Scene {
  size: vec2f,
  time: f32,
  snow: f32,
}
@group(0) @binding(0) var<uniform> scene: Scene;

struct Sprite {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) tint: vec4f,
}

fn random(n: u32) -> f32 {
  var x = n * 747796405u + 2891336453u;
  x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
  return f32((x >> 22u) ^ x) / 4294967296.0;
}

fn sprite(corner: vec2f, center: vec2f, radius: f32, color: vec3f, alpha: f32) -> Sprite {
  let xy = (center + corner * radius) / scene.size * 2.0 - 1.0;
  return Sprite(vec4f(xy.x, -xy.y, 0, 1), corner, vec4f(color, alpha));
}

@vertex fn vertex(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Sprite {
  let corners = array(vec2f(-1,-1), vec2f(1,-1), vec2f(-1,1), vec2f(-1,1), vec2f(1,-1), vec2f(1,1));
  let uv = corners[v];
  let t = scene.time;
  if (i < u32(scene.snow)) {
    let depth = random(i + 500u);
    let phase = random(i) * 6.28;
    let fall = (t * (18.0 + 55.0 * depth) + random(i + 900u) * scene.size.y) % (scene.size.y + 24.0);
    let drift = 24.0 * sin(phase + t * 0.55) + 11.0 * sin(phase + t * 1.2);
    let x = (random(i + 1100u) * scene.size.x + t * 7.0 + drift + 50.0) % (scene.size.x + 20.0);
    return sprite(uv, vec2f(x - 10.0, fall - 12.0), 3.0 + 7.0 * depth,
      vec3f(0.65,0.86,1), 0.38 + 0.42 * depth + 0.16 * sin(t + phase));
  }

  // Evaluate each trail at progressively earlier times along the same orbit.
  let index = i - u32(scene.snow);
  let trail = f32(index % 16u) / 16.0;
  let spark = (index / 16u) % 96u;
  let slot = index / 1536u;
  let clock = t + f32(slot) * 2.2;
  let seed = u32(clock / 4.4) * 101u + slot * 173u;
  let age = clock % 4.4 - 1.15;
  let side = 0.13 + random(seed) * 0.13;
  let center = scene.size * vec2f(select(side, 1.0 - side, slot == 1u),
    0.115 + random(seed + 3u) * select(0.38, 0.09, scene.size.x < 720.0));
  let palette = array(vec3f(0.1,0.87,1), vec3f(1,0.39,0.59), vec3f(1,0.69,0.18),
    vec3f(0.63,0.4,1), vec3f(0.23,1,0.68));
  let hue = palette[seed % 5u];
  let gold = vec3f(1,0.79,0.38);
  let invisible = Sprite(vec4f(2,2,0,1), uv, vec4f(0));

  if (age < 0.0) {
    if (spark >= 6u) { return invisible; }
    let tail = (f32(spark) + trail) / 6.0;
    let remaining = -age + tail * 0.33;
    let rise = remaining * (0.28 + 0.55 * remaining);
    let offset = vec2f((random(seed + 8u) - 0.5) * 160.0 * remaining +
      tail * (random(index) - 0.5) * 9.0, rise * (scene.size.y - center.y));
    return sprite(uv, center + offset, 3.0 + 7.0 * pow(1.0 - tail, 8.0), gold, 1.0 - tail);
  }

  let radius = min(scene.size.x * 0.21, scene.size.y * 0.23);
  if (spark == 0u) {
    if (trail > 0.0 || age > 0.38) { return invisible; }
    return sprite(uv, center, radius * (0.32 + age), mix(hue, vec3f(1), 0.6),
      1.0 - smoothstep(0.0, 0.38, age));
  }
  let key = seed * 131u + spark;
  let life = 1.4 + random(key) * 1.5;
  let elapsed = age - trail * (0.035 + age * 0.18);
  if (elapsed < 0.0 || elapsed > life) { return invisible; }
  let ring = seed % 3u == 0u;
  let angle = select(random(key + 300u), f32(spark) / 95.0, ring) * 6.283185;
  let speed = select(0.28 + random(key + 600u) * 0.83, 0.96, ring);
  let distance = speed * (1.0 - exp(-2.1 * elapsed));
  let gravity = select(0.085, 0.17, seed % 3u == 1u);
  let offset = vec2f(cos(angle), sin(angle)) * distance +
    vec2f(0.045, gravity) * elapsed * elapsed;
  let glitter = 0.74 + 0.26 * sin(elapsed * 24.0 + f32(key));
  let fade = (1.0 - smoothstep(0.32, life, elapsed)) * (1.0 - trail);
  let color = mix(select(hue, gold, spark % 5u == 0u), vec3f(1), 0.65 * exp(-elapsed * 5.0));
  return sprite(uv, center + offset * radius, mix(2.0, 8.0, pow(1.0 - trail, 4.0)),
    color, glitter * fade);
}

@fragment fn fragment(s: Sprite) -> @location(0) vec4f {
  let r = dot(s.uv, s.uv);
  let core = exp(-18.0 * r);
  let opacity = s.tint.a * (core + 0.18 * exp(-4.0 * r)) * (1.0 - smoothstep(0.6, 1.0, r));
  let a = min(1.0, opacity);
  return vec4f(mix(s.tint.rgb, vec3f(1), core * 0.46) * a, a);
}
