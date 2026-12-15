// Following the log: new lines that carry the addon's prefix are messages.
//
//     ~LFGB1 <msgId> <part>/<parts> <data>
//
// A long message comes in several lines (parts), joined back here.
use crate::{emit_status, now_ms, on_lookup, App};
use regex::Regex;
use serde_json::Value;
use std::collections::HashMap;
use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::sync::LazyLock;
use std::time::Duration;
use tauri::{AppHandle, Manager};

const POLL: Duration = Duration::from_millis(200);
const PREFIX: &str = "~LFGB1 ";
static PART: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?s)^(\d+) (\d+)/(\d+) (.*)$").unwrap());

#[derive(Default)]
pub struct Parts(HashMap<String, Vec<String>>);

impl Parts {
    // the whole message once its last part is in
    pub fn line(&mut self, line: &str) -> Option<Value> {
        let at = line.find(PREFIX)?;
        let m = PART.captures(&line[at + PREFIX.len()..])?;
        let (id, part, total, data) = (&m[1], &m[2], &m[3], &m[4]);
        let json = if total == "1" {
            data.to_string()
        } else {
            let part: usize = part.parse().ok()?;
            let total: usize = total.parse().ok()?;
            if part == 0 {
                return None;
            }
            let mut got = if part == 1 { Vec::new() } else { self.0.remove(id).unwrap_or_default() };
            if got.len() != part - 1 {
                return None; // a part went missing: drop the message
            }
            got.push(data.to_string());
            if got.len() < total {
                self.0.insert(id.to_string(), got);
                return None;
            }
            got.concat()
        };
        serde_json::from_str(&json).ok()
    }
}

pub fn start(app: AppHandle) {
    std::thread::spawn(move || {
        let mut follower = Follower::default();
        loop {
            follower.poll(&app);
            std::thread::sleep(POLL);
        }
    });
}

#[derive(Default)]
struct Follower {
    path: String,
    offset: Option<u64>, // None: not opened yet, start at the end (old lines are not replayed)
    rest: Vec<u8>,
    parts: Parts,
}

impl Follower {
    fn poll(&mut self, app: &AppHandle) {
        let state = app.state::<App>();
        let (path, found) = {
            let inner = state.0.lock().unwrap();
            (inner.log.path.clone(), inner.log.found)
        };
        if path != self.path {
            *self = Follower { path: path.clone(), ..Default::default() };
        }
        let set_found = |found: bool| {
            state.0.lock().unwrap().log.found = found;
            emit_status(app);
        };

        let Ok(size) = std::fs::metadata(&path).map(|m| m.len()) else {
            if found {
                set_found(false);
            }
            self.offset = Some(0); // when the file appears, read it from the start
            return;
        };
        if !found {
            set_found(true);
        }
        let offset = *self.offset.get_or_insert(size);
        if size < offset {
            // the game started a new log
            self.offset = Some(0);
            self.rest.clear();
        }
        let offset = self.offset.unwrap();
        if size == offset {
            return;
        }
        let mut buf = Vec::with_capacity((size - offset) as usize);
        let read = File::open(&path).and_then(|mut f| {
            f.seek(SeekFrom::Start(offset))?;
            f.take(size - offset).read_to_end(&mut buf)
        });
        if let Err(err) = read {
            eprintln!("reading the log failed: {err}");
            return;
        }
        self.offset = Some(offset + buf.len() as u64);
        self.rest.extend_from_slice(&buf);

        let mut messages = Vec::new();
        while let Some(nl) = self.rest.iter().position(|&b| b == b'\n') {
            let line: Vec<u8> = self.rest.drain(..=nl).collect();
            let text = String::from_utf8_lossy(&line[..nl]);
            if let Some(msg) = self.parts.line(text.strip_suffix('\r').unwrap_or(&text)) {
                messages.push(msg);
            }
        }
        for msg in messages {
            state.0.lock().unwrap().log.last_data = Some(now_ms());
            self.on_message(app, msg);
        }
    }

    fn on_message(&mut self, app: &AppHandle, msg: Value) {
        match msg["t"].as_str() {
            Some("hello") => {
                let session = serde_json::json!({
                    "player": msg["player"], "realm": msg["realm"], "region": msg["region"],
                    "addon": msg["addon"], "id": msg["session"],
                });
                app.state::<App>().0.lock().unwrap().session = Some(session);
                self.parts = Parts::default();
                emit_status(app);
            }
            Some("lookup") => {
                let open = msg["open"] != false;
                tauri::async_runtime::spawn(on_lookup(app.clone(), msg, open));
            }
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn joins_parts() {
        let mut p = Parts::default();
        assert_eq!(p.line("12/14 21:00:00.000  ~LFGB1 1 1/1 {\"t\":\"hello\"}").unwrap()["t"], "hello");
        assert!(p.line("x ~LFGB1 2 1/2 {\"t\":\"look").is_none());
        assert_eq!(p.line("x ~LFGB1 2 2/2 up\"}").unwrap()["t"], "lookup");
        // a missing first part drops the message
        assert!(p.line("x ~LFGB1 3 2/2 up\"}").is_none());
        assert!(p.line("no prefix here").is_none());
    }
}
