struct Scene {
  size: vec2f,
  time: f32,
  snow: f32,
  // Seconds since launch, serial number, side, ascent duration.
  shells: array<vec4f, 4>,
}
@group(0) @binding(0) var<uniform> scene: Scene;

struct Sprite {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) tint: vec4f,
  @location(2) ribbon: f32,
}

fn random(n: u32) -> f32 {
  var x = n * 747796405u + 2891336453u;
  x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
  return f32((x >> 22u) ^ x) / 4294967296.0;
}

fn sprite(corner: vec2f, center: vec2f, radius: f32, color: vec3f, alpha: f32) -> Sprite {
  let xy = (center + corner * radius) / scene.size * 2.0 - 1.0;
  return Sprite(vec4f(xy.x, -xy.y, 0, 1), corner, vec4f(color, alpha), 0.0);
}

// The projection of a sphere gives a denser rim without evenly spaced spokes.
fn sphere(key: u32) -> vec3f {
  let z = random(key + 1u) * 2.0 - 1.0;
  let angle = random(key) * 6.283185;
  return vec3f(vec2f(cos(angle), sin(angle)) * sqrt(max(0.0, 1.0 - z*z)), z);
}

const acceleration = vec2f(0.056, 0.58);

// Integrated linear drag. Gravity bends the path as the initial impulse decays.
fn travel(velocity: vec2f, seconds: f32, drag: f32) -> vec2f {
  let terminal = acceleration / drag;
  return terminal * seconds + (velocity - terminal) * ((1.0 - exp(-drag * seconds)) / drag);
}

// Thin continuous segments keep fast sparks from turning into rows of dots.
fn streak(uv: vec2f, a: vec2f, b: vec2f, width: f32, color: vec3f, alpha: f32) -> Sprite {
  let axis = b - a;
  let normal = vec2f(-axis.y, axis.x) / max(length(axis), 0.001);
  let point = mix(a, b, uv.x * 0.5 + 0.5) + normal * uv.y * width;
  let xy = point / scene.size * 2.0 - 1.0;
  return Sprite(vec4f(xy.x, -xy.y, 0, 1), uv, vec4f(color, alpha), 1.0);
}

const chrysanthemum = 0u;
const willow = 1u;
const saturn = 2u;
const crossette = 3u;
const palm = 4u;
const peony = 5u;
const styleCount = 6u;
const gold = vec3f(1.0, 0.68, 0.25);
const whiteHot = vec3f(1.0, 0.95, 0.79);
const copper = vec3f(1.0, 0.32, 0.065);
const shellSize = 128u + 144u * 16u;

fn firework(uv: vec2f, index: u32, t: f32) -> Sprite {
  let hidden = Sprite(vec4f(2,2,0,1), uv, vec4f(0), 0.0);
  let shell = scene.shells[index / shellSize];
  let local = index % shellSize;
  let serial = u32(shell.y);
  let seed = 137u * serial + 47u;
  // Each sequence contains every style, with a changing starting point.
  let sequence = (max(1u, serial) - 1u) / styleCount;
  let style = (serial + u32(random(sequence) * f32(styleCount))) % styleCount;
  let launchTime = shell.w;
  let age = shell.x - launchTime;

  let narrow = scene.size.x < 720.0;
  let baseRadius = min(scene.size.x * select(0.185, 0.232, narrow), scene.size.y * 0.225);
  let radius = baseRadius * mix(0.8, 1.25, random(seed + 6u));
  let side = 0.15 + 0.12 * random(seed + 2u);
  let altitude = random(seed + 3u);
  let center = vec2f(scene.size.x * select(side, 1.0 - side, shell.z == 1.0),
    select(scene.size.y * (0.20 + 0.31 * altitude), baseRadius * (0.81 + 0.36 * altitude), narrow));
  let palette = array(vec3f(1,0.105,0.17), vec3f(0.16,0.68,1), vec3f(1,0.22,0.62),
    vec3f(0.05,0.95,0.53), vec3f(0.57,0.27,1), gold, vec3f(0.36,0.95,1));
  let hue = palette[u32(random(seed + 4u) * 7.0) % 7u];
  let warm = style == willow || style == palm;
  let primary = select(hue, gold, warm);

  // A short-lived cloud of smoke catches the light of the opening shell.
  if (local >= 96u && local < 128u) {
    if (age < 0.0 || age > 1.65) { return hidden; }
    let puff = sphere(seed * 193u + local * 3u);
    let spread = 0.07 + 0.45 * (1.0 - exp(-2.6 * age));
    let drift = vec2f(0.09, -0.035) * age;
    let pos = center + radius * (puff.xy * spread + drift);
    let size = radius * (0.24 + 0.24 * age + 0.12 * puff.z);
    let opacity = (0.05 + 0.024 * puff.z) * exp(-1.65 * age);
    return sprite(uv, pos, size, mix(primary, vec3f(0.48), age * 0.55), opacity);
  }

  // Burning lift charge, followed by sparks that linger after the shell opens.
  if (local < 128u) {
    if (local == 0u) {
      if (age < 0.0 || age > 0.5) { return hidden; }
      return sprite(uv, center, radius * (0.45 + age), mix(primary, whiteHot, 0.48),
        0.84 * exp(-9.0 * age));
    }
    let key = seed * 257u + local;
    let lag = fract(random(key + 401u) + t * 1.55) / 1.55;
    let sampleAge = age - select(lag, 0.0, local == 1u);
    if (sampleAge > 0.0 || sampleAge < -launchTime) { return hidden; }
    let u = -sampleAge / launchTime;
    let rise = (scene.size.y - center.y) * u * (0.33 + 0.67 * u);
    let lean = (random(seed + 5u) - 0.5) * baseRadius * 1.25;
    let pos = center + vec2f(lean * u + baseRadius * 0.05 * sin(u * 4.0), rise);
    if (local == 1u) { return sprite(uv, pos, 9.5, whiteHot, 1.0); }
    let drift = vec2f((random(key + 1u) - 0.5) * 40.0, 80.0 * lag) * lag;
    return sprite(uv, pos + drift, 2.0 + 2.5 * random(key + 2u),
      mix(whiteHot, copper, min(lag * 3.6, 1.0)), exp(-5.6 * lag));
  }
  if (age <= 0.0) { return hidden; }

  let star = (local - 128u) / 16u;
  let part = (local - 128u) % 16u;
  if (part > 8u && !warm) { return hidden; }
  let key = 1024u * seed + star;
  let parent = 1024u * seed + star / 4u;
  let direction = sphere(key * 11u);
  let inner = star < 32u;
  var origin = vec2f(0);
  var seconds = age;
  let speed = (1.48 + random(key + 201u) * 0.42) * (1.0 + 0.13 * direction.z);
  var velocity = direction.xy * speed;
  var color = primary;
  var drag = 1.75;
  var life = 1.4 + 0.85 * random(key + 410u);
  var trailTime = 0.32;
  let sparkle = select(0.84, 1.0, style == willow);

  switch style {
    case chrysanthemum: {
      if (inner) { velocity *= 0.44; color = whiteHot; }
      trailTime = 0.44;
    }
    case willow: {
      // Long golden willow branches break up into independently cooling embers.
      velocity *= 0.72;
      drag = 1.17;
      life = 2.3 + 0.76 * random(key + 33u);
      trailTime = 0.83;
    }
    case saturn: {
      if (star < 80u) {
        let theta = (f32(star) + random(key) * 0.45) * 6.283185 / 80.0;
        let tilt = random(seed + 7u) * 3.14;
        let axis = vec2f(cos(tilt), sin(tilt));
        let ringSpeed = 1.93 + 0.14 * random(key + 80u);
        velocity = ringSpeed * (axis * cos(theta) + 0.46 * vec2f(-axis.y, axis.x) * sin(theta));
        color = whiteHot;
      } else {
        velocity *= 0.42;
      }
      trailTime = 0.14;
    }
    case crossette: {
      // A single star splits into four fragments with inherited momentum.
      let split = 0.54 + random(parent + 93u) * 0.29;
      let initial = sphere(parent * 11u).xy * 1.55;
      if (age < split) {
        if (star % 4u != 0u) { return hidden; }
        velocity = initial;
      } else {
        origin = travel(initial, split, drag);
        let angle = f32(star % 4u) * 1.570796 + random(parent + 88u) * 6.28;
        let terminal = acceleration / drag;
        velocity = mix(terminal, initial, exp(-drag * split)) + vec2f(cos(angle), sin(angle)) * 0.64;
        seconds -= split;
        color = mix(hue, whiteHot, 0.48);
        life *= 0.62;
        trailTime = 0.21;
      }
    }
    case palm: {
      let branch = star / 12u;
      let angle = f32(branch) * 0.523599 + random(seed + 7u) + 0.25 * random(seed + branch);
      velocity = vec2f(cos(angle), sin(angle)) * (1.1 + random(key) * 0.46)
        + direction.xy * 0.095 - vec2f(0, 0.38);
      drag = 1.43;
      trailTime = 0.68;
    }
    case peony: {
      velocity *= 0.94;
      trailTime = 0.085;
      color = mix(hue, palette[(seed + 2u) % 7u], smoothstep(0.48, 0.98, age));
    }
    default: { return hidden; }
  }

  let rand = random(key + 510u);
  let heat = mix(color, whiteHot, 0.78 * exp(-seconds * 6.0));
  let tint = mix(heat, copper, select(0.0, 0.86 * smoothstep(0.55, life, seconds), warm));
  let strength = (0.73 + 0.27 * rand) * (1.0 - smoothstep(life * 0.36, life, seconds));
  if (part == 0u) {
    if (seconds >= life) { return hidden; }
    let head = center + radius * (origin + travel(velocity, seconds, drag));
    let flicker = 0.84 + 0.16 * sin(28.0 * seconds + 80.0 * rand);
    let size = (4.4 + 3.2 * rand) * select(1.0, 0.76, narrow);
    return sprite(uv, head, size, tint, strength * flicker);
  }

  if (part <= 8u) {
    if (seconds >= life) { return hidden; }
    let span = min(seconds, trailTime);
    let fraction = f32(part - 1u) * 0.125;
    let start = seconds - span * fraction;
    let headPos = center + radius * (origin + travel(velocity, start, drag));
    let tailPos = center + radius * (origin + travel(velocity, start - span * 0.125, drag));
    let opacity = 0.78 * strength * (1.0 - fraction) * smoothstep(0.0, 0.17, seconds);
    return streak(uv, headPos, tailPos, select(2.5, 1.7, narrow), tint, opacity);
  }

  // Fixed emission times keep drifting sparks attached to the path they came from.
  let emberKey = key * 31u + 3u * part;
  let born = (f32(part - 9u) + random(emberKey)) * life / 7.0;
  let cooling = (seconds - born) / (0.25 + 0.39 * random(emberKey + 55u));
  if (cooling < 0.0 || cooling > 1.0) { return hidden; }
  let drift = vec2f(random(emberKey + 44u) * 0.09 - 0.03, cooling * 0.08);
  let pos = center + radius * (origin + travel(velocity, born, drag) + drift * cooling);
  let twinkle = 0.64 + 0.36 * sin(cooling * 14.0 + 40.0 * rand);
  return sprite(uv, pos, 3.6, mix(whiteHot, copper, cooling),
    sparkle * twinkle * (1.0 - cooling) * (1.0 - smoothstep(0.6 * life, life, born)));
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

  var spark = firework(uv, i - u32(scene.snow), t);
  // Leave the text readable where narrow layouts have no empty side margins.
  spark.tint.a *= mix(0.52, 1.0, smoothstep(480.0, 850.0, scene.size.x));
  return spark;
}

@fragment fn fragment(s: Sprite) -> @location(0) vec4f {
  if (s.ribbon > 0.5) {
    let across = s.uv.y * s.uv.y;
    let a = (0.8 * exp(-16.0 * across) + 0.2 * exp(-3.0 * across)) * s.tint.a;
    return vec4f(s.tint.rgb * a, a);
  }
  let r = dot(s.uv, s.uv);
  let core = exp(-18.0 * r);
  let opacity = s.tint.a * (core + 0.18 * exp(-4.0 * r)) * (1.0 - smoothstep(0.6, 1.0, r));
  let a = min(1.0, opacity);
  return vec4f(mix(s.tint.rgb, vec3f(1), core * 0.46) * a, a);
}
