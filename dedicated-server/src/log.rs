use serde::Serialize;
use std::{collections::VecDeque, sync::Mutex, time::{SystemTime, UNIX_EPOCH}};

#[derive(Serialize, Clone, Debug)]
pub struct Line { pub seq: u64, pub time: u64, pub level: &'static str, pub kind: &'static str, pub text: String }
#[derive(Default)]
pub struct Log { lines: Mutex<(u64, VecDeque<Line>)> }
pub fn now_ms() -> u64 { SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64) }

/// Never pass join tokens, codes or session keys to these.
impl Log {
    pub fn add(&self, level: &'static str, kind: &'static str, text: impl Into<String>) {
        // Player names reach the log, so strip control characters that could forge lines.
        let text: String = text.into().chars().filter(|c| !c.is_control()).collect();
        println!("[{level}] {kind}: {text}");
        let mut l = self.lines.lock().unwrap();
        l.0 += 1;
        let seq = l.0;
        l.1.push_back(Line { seq, time: now_ms(), level, kind, text });
        if l.1.len() > 2000 { l.1.pop_front(); }
    }
    pub fn info(&self, kind: &'static str, t: impl Into<String>) { self.add("info", kind, t) }
    pub fn warn(&self, kind: &'static str, t: impl Into<String>) { self.add("warn", kind, t) }
    pub fn error(&self, kind: &'static str, t: impl Into<String>) { self.add("error", kind, t) }
    pub fn after(&self, seq: u64) -> Vec<Line> { self.lines.lock().unwrap().1.iter().filter(|l| l.seq > seq).cloned().collect() }
}
