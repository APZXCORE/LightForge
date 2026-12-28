use lightforge_protocol::Wall;
use std::ops::{Add, Mul, Sub};

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct V2 { pub x: f32, pub y: f32 }
pub const fn v(x: f32, y: f32) -> V2 { V2 { x, y } }
impl Add for V2 { type Output = V2; fn add(self, o: V2) -> V2 { v(self.x + o.x, self.y + o.y) } }
impl Sub for V2 { type Output = V2; fn sub(self, o: V2) -> V2 { v(self.x - o.x, self.y - o.y) } }
impl Mul<f32> for V2 { type Output = V2; fn mul(self, k: f32) -> V2 { v(self.x * k, self.y * k) } }
impl V2 {
    pub fn len(self) -> f32 { self.x.hypot(self.y) }
    pub fn dot(self, o: V2) -> f32 { self.x * o.x + self.y * o.y }
    pub fn norm(self) -> V2 { let l = self.len(); if l < 1e-5 { v(0.0, 0.0) } else { self * (1.0 / l) } }
    pub fn angle(self) -> f32 { self.y.atan2(self.x) }
    pub fn from_angle(a: f32) -> V2 { v(a.cos(), a.sin()) }
}

/// Small deterministic generator, so matches can be replayed in tests.
#[derive(Clone)]
pub struct Rng(pub u64);
impl Rng {
    pub fn f(&mut self) -> f32 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        ((z ^ (z >> 31)) >> 40) as f32 / (1u64 << 24) as f32
    }
    pub fn range(&mut self, a: f32, b: f32) -> f32 { a + (b - a) * self.f() }
    pub fn pick(&mut self, n: usize) -> usize { ((self.f() * n as f32) as usize).min(n.saturating_sub(1)) }
}

/// Distance along `dir` (unit) at which a ray meets a wall, up to `max`.
pub fn ray_walls(from: V2, dir: V2, max: f32, walls: &[Wall]) -> f32 {
    let mut best = max;
    for w in walls {
        let (mut lo, mut hi) = (0.0f32, best);
        for (o, d, c, h) in [(from.x, dir.x, w.x, w.hx), (from.y, dir.y, w.y, w.hy)] {
            if d.abs() < 1e-6 {
                if (o - c).abs() > h { hi = -1.0; }
            } else {
                let (a, b) = ((c - h - o) / d, (c + h - o) / d);
                lo = lo.max(a.min(b));
                hi = hi.min(a.max(b));
            }
        }
        if lo <= hi { best = best.min(lo); }
    }
    best
}
pub fn sees(a: V2, b: V2, walls: &[Wall]) -> bool {
    let d = b - a;
    let l = d.len();
    ray_walls(a, d.norm(), l, walls) >= l - 1e-3
}
/// Distance along a unit ray to a circle, if hit within `max`.
pub fn ray_circle(from: V2, dir: V2, max: f32, c: V2, r: f32) -> Option<f32> {
    let m = c - from;
    if m.len() <= r { return Some(0.0); }
    let along = m.dot(dir);
    let off = m.dot(m) - along * along;
    if along < 0.0 || off > r * r { return None; }
    let t = along - (r * r - off).sqrt();
    (t <= max).then_some(t)
}
/// Height of whatever is underfoot: the ground, or the top of low cover.
pub fn floor_at(p: V2, z: f32, walls: &[Wall]) -> f32 {
    walls.iter().filter(|w| w.h <= z + 0.3 && (p.x - w.x).abs() < w.hx + 0.25 && (p.y - w.y).abs() < w.hy + 0.25).map(|w| w.h).fold(0.0, f32::max)
}
pub fn push_out(p: V2, r: f32, half: f32, walls: &[Wall]) -> V2 { push_out_at(p, 0.0, r, half, walls) }
/// Cover lower than your feet no longer blocks you.
pub fn push_out_at(mut p: V2, z: f32, r: f32, half: f32, walls: &[Wall]) -> V2 {
    for w in walls.iter().filter(|w| z <= 0.0 || w.h > z + 0.3) {
        let near = v(p.x.clamp(w.x - w.hx, w.x + w.hx), p.y.clamp(w.y - w.hy, w.y + w.hy));
        let d = p - near;
        let l = d.len();
        if l < 1e-5 {
            let (dx, dy) = (p.x - w.x, p.y - w.y);
            if w.hx - dx.abs() < w.hy - dy.abs() { p.x = w.x + (w.hx + r) * if dx < 0.0 { -1.0 } else { 1.0 }; }
            else { p.y = w.y + (w.hy + r) * if dy < 0.0 { -1.0 } else { 1.0 }; }
        } else if l < r { p = near + d * (r / l); }
    }
    v(p.x.clamp(r - half, half - r), p.y.clamp(r - half, half - r))
}
