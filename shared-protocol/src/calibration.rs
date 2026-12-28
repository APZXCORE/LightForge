//! Fits a phone's gravity-aligned AR space to the printed board: yaw plus translation.
//! ARCore's Y axis already points up, so solving only yaw avoids tilting the arena from noisy taps.

/// Board corners in shared arena metres (x, z), clockwise from the corner marked 1. A4 landscape target.
pub const BOARD: [[f32; 2]; 4] = [[-0.12, -0.08], [0.12, -0.08], [0.12, 0.08], [-0.12, 0.08]];
pub const MAX_ERROR_M: f32 = 0.015;

#[derive(Clone, Copy, Debug)]
pub struct Fit { pub yaw: f32, pub offset: [f32; 3], pub error_m: f32 }

/// Returns the transform `shared = rotate_y(yaw) * local + offset`, or why the points are unusable.
pub fn solve(p: &[[f32; 3]; 4]) -> Result<Fit, &'static str> {
    if p.iter().flatten().any(|v| !v.is_finite() || v.abs() > 1000.0) { return Err("Those points are not valid."); }
    let c = [0, 1, 2].map(|k| p.iter().map(|q| q[k]).sum::<f32>() / 4.0);
    let (mut dot, mut cross) = (0.0, 0.0);
    for (q, b) in p.iter().zip(BOARD) {
        let (x, z) = (q[0] - c[0], q[2] - c[2]);
        dot += x * b[0] + z * b[1];
        cross += z * b[0] - x * b[1];
    }
    if dot.hypot(cross) < 1e-4 { return Err("The points are too close together."); }
    let yaw = cross.atan2(dot);
    let (s, k) = yaw.sin_cos();
    let rot = |x: f32, z: f32| (k * x + s * z, -s * x + k * z);
    let (cx, cz) = rot(c[0], c[2]);
    let offset = [-cx, -c[1], -cz];
    let sq: f32 = p.iter().zip(BOARD).map(|(q, b)| {
        let (x, z) = rot(q[0], q[2]);
        (x + offset[0] - b[0]).powi(2) + (q[1] + offset[1]).powi(2) + (z + offset[2] - b[1]).powi(2)
    }).sum();
    Ok(Fit { yaw, offset, error_m: (sq / 4.0).sqrt() })
}

#[cfg(test)]
mod tests {
    use super::*;
    fn phone(yaw: f32, t: [f32; 3]) -> [[f32; 3]; 4] {
        // Inverse of the fit: local = rotate_y(-yaw) * (shared - t)
        let (s, k) = yaw.sin_cos();
        BOARD.map(|b| { let (x, z) = (b[0] - t[0], b[1] - t[2]); [k * x - s * z, -t[1], s * x + k * z] })
    }
    #[test]
    fn two_phones_agree_on_a_shared_point() {
        for (yaw, t) in [(0.7, [1.0, -0.4, 2.0]), (-2.4, [-3.0, 0.9, 0.2])] {
            let f = solve(&phone(yaw, t)).unwrap();
            assert!((f.yaw - yaw).abs() < 1e-3 && f.error_m < 1e-3, "{f:?}");
            for i in 0..3 { assert!((f.offset[i] - t[i]).abs() < 1e-3, "{f:?}"); }
        }
    }
    #[test]
    fn wrong_order_and_bad_values_are_caught() {
        let mut p = phone(0.3, [0.0; 3]);
        p.swap(0, 1);
        assert!(solve(&p).map(|f| f.error_m > MAX_ERROR_M).unwrap_or(true));
        assert!(solve(&[[f32::NAN; 3]; 4]).is_err());
        assert!(solve(&[[1.0; 3]; 4]).is_err());
    }
}
