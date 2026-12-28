//! Prints a battle royale layout as JSON, for checking the client without a server.
fn main() {
    let m = lightforge_sim::data::big_map(lightforge_protocol::Map::NeonCity);
    let rows: Vec<String> = m.walls.iter().map(|w| format!(r#"{{"x":{},"y":{},"hx":{},"hy":{},"h":{},"kind":"{}"}}"#, w.x, w.y, w.hx, w.hy, w.h, format!("{:?}", w.kind).to_lowercase())).collect();
    println!("[{}]", rows.join(","));
}
