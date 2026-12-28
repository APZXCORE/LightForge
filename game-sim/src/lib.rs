//! Deterministic, authoritative LIGHTFORGE match rules. No I/O and no clock: callers drive `World::step`.
pub mod ai;
pub mod data;
pub mod geom;
pub mod world;
pub use world::{Config, World, TICK};
