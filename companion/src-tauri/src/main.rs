// Companion for the LfgBuddy log export: follows the game's Logs\General.log.
// When you click "Armory" on a player in game it opens their armory profile in
// your default browser, and reads the profile's data so this window can show
// everyone you looked up as cards, side by side.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod armory;
mod tail;

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{SystemTime, UNIX_EPOCH};
use tauri::{AppHandle, Emitter, Manager, State};
use tauri_plugin_dialog::DialogExt;
use tauri_plugin_opener::OpenerExt;

const HISTORY: usize = 40;

// ---------------------------------------------------------------------------
// Settings, kept in the app's config folder
// ---------------------------------------------------------------------------
#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Settings {
    pub log_path: String,
    // also show a profile in the default browser when it is looked up in game
    pub auto_open: bool,
    // where the search box looks people up: "us" or "eu"
    pub region: String,
}

impl Default for Settings {
    fn default() -> Self {
        Settings { log_path: default_log_path(), auto_open: true, region: "us".into() }
    }
}

// the first usual install folder that has the log, else the first of them
fn default_log_path() -> String {
    let tail = Path::new("_forever_").join("Logs").join("General.log");
    let roots: &[&str] = if cfg!(windows) {
        &[
            r"C:\Program Files (x86)\World of Warcraft",
            r"C:\Program Files\World of Warcraft",
            r"D:\World of Warcraft",
            r"E:\World of Warcraft",
        ]
    } else {
        &["/Applications/World of Warcraft"]
    };
    let candidates: Vec<PathBuf> = roots.iter().map(|r| Path::new(r).join(&tail)).collect();
    candidates.iter().find(|p| p.exists()).unwrap_or(&candidates[0]).to_string_lossy().into_owned()
}

fn settings_file(app: &AppHandle) -> Option<PathBuf> {
    app.path().app_config_dir().ok().map(|d| d.join("settings.json"))
}

fn load_settings(app: &AppHandle) -> Settings {
    settings_file(app)
        .and_then(|f| std::fs::read_to_string(f).ok())
        .and_then(|text| serde_json::from_str(&text).ok())
        .unwrap_or_default()
}

fn save_settings(app: &AppHandle, settings: &Settings) -> Result<(), String> {
    let file = settings_file(app).ok_or("no config folder")?;
    if let Some(dir) = file.parent() {
        std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    std::fs::write(file, serde_json::to_string_pretty(settings).unwrap()).map_err(|e| e.to_string())
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------
#[derive(Clone, Serialize)]
pub struct LogStatus {
    pub path: String,
    pub found: bool,
    #[serde(rename = "lastData")]
    pub last_data: Option<u64>,
}

#[derive(Clone, Serialize)]
struct Lookup {
    id: u64,
    key: String,
    name: String,
    class: Option<String>,
    level: Option<Value>,
    region: String,
    at: u64,
    links: Vec<armory::Link>,
    result: Option<Value>,
    opened: bool,
}

pub struct Inner {
    pub settings: Settings,
    pub log: LogStatus,
    pub session: Option<Value>,
    lookups: Vec<Lookup>,
    next_id: u64,
}

pub struct App(pub Mutex<Inner>);

pub fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

pub fn status(inner: &Inner) -> Value {
    json!({ "log": inner.log, "session": inner.session, "settings": inner.settings })
}

pub fn emit_status(app: &AppHandle) {
    let st = status(&app.state::<App>().0.lock().unwrap());
    let _ = app.emit("status", st);
}

// open: also show the profile in the default browser
pub async fn on_lookup(app: AppHandle, msg: Value, open: bool) {
    let Some(name) = msg["name"].as_str().map(str::trim).filter(|n| !n.is_empty()) else { return };
    let state = app.state::<App>();
    let lookup = {
        let mut inner = state.0.lock().unwrap();
        let session_region = inner.session.as_ref().and_then(|s| s["region"].as_str().map(String::from));
        let region = armory::clean_region(msg["region"].as_str().filter(|r| !r.is_empty()).or(session_region.as_deref()));
        let key = format!("{region}/{}", armory::slug(name));
        // looked up before: the same card moves to the front
        let old = inner.lookups.iter().position(|l| l.key == key).map(|i| inner.lookups.remove(i));
        let str_or = |v: &Value| v.as_str().filter(|s| !s.is_empty()).map(String::from);
        let lookup = Lookup {
            id: inner.next_id,
            key,
            name: name.to_string(),
            class: str_or(&msg["class"]).or_else(|| old.as_ref().and_then(|o| o.class.clone())),
            level: Some(msg["level"].clone())
                .filter(|v| !v.is_null() && v != &json!(0))
                .or_else(|| old.as_ref().and_then(|o| o.level.clone())),
            links: armory::links(name, &region),
            region,
            at: now_ms(),
            result: None,
            opened: false,
        };
        inner.next_id += 1;
        inner.lookups.insert(0, lookup.clone());
        inner.lookups.truncate(HISTORY);
        let _ = app.emit("lookup", json!({ "lookup": lookup, "replaces": old.map(|o| o.id) }));
        lookup
    };

    let url = &lookup.links[0].url;
    let result = armory::read_profile(url).await;
    let found = result["status"] == 200 && result["missing"].is_null();
    let opened = {
        let mut inner = state.0.lock().unwrap();
        let opened = open && inner.settings.auto_open && found;
        if let Some(l) = inner.lookups.iter_mut().find(|l| l.id == lookup.id) {
            l.result = Some(result.clone());
            l.opened = opened;
        }
        opened
    };
    if opened {
        if let Err(err) = app.opener().open_url(url, None::<&str>) {
            eprintln!("could not open the browser: {err}");
        }
    }
    let _ = app.emit("profile", json!({ "id": lookup.id, "result": result, "opened": opened }));
}

// ---------------------------------------------------------------------------
// Commands the page calls
// ---------------------------------------------------------------------------
#[tauri::command]
fn snapshot(state: State<App>) -> Value {
    let inner = state.0.lock().unwrap();
    let mut out = status(&inner);
    out["lookups"] = json!(inner.lookups);
    out
}

// the search box on the page: look someone up without the game, in the region from the settings
#[tauri::command]
fn lookup(app: AppHandle, state: State<App>, name: String) {
    let region = state.0.lock().unwrap().settings.region.clone();
    tauri::async_runtime::spawn(on_lookup(app, json!({ "name": name, "region": region }), false));
}

#[tauri::command]
fn remove(app: AppHandle, state: State<App>, id: String) {
    let mut inner = state.0.lock().unwrap();
    if id == "all" {
        inner.lookups.clear();
    } else {
        inner.lookups.retain(|l| l.id.to_string() != id);
    }
    let _ = app.emit("removed", json!({ "id": id }));
}

#[tauri::command]
fn set_settings(app: AppHandle, state: State<App>, mut settings: Settings) -> Result<(), String> {
    settings.region = armory::clean_region(Some(&settings.region));
    save_settings(&app, &settings)?;
    {
        let mut inner = state.0.lock().unwrap();
        if inner.settings.log_path != settings.log_path {
            inner.log = LogStatus { path: settings.log_path.clone(), found: false, last_data: None };
        }
        inner.settings = settings;
    }
    emit_status(&app);
    Ok(())
}

// a file picker for General.log; None when cancelled
#[tauri::command]
async fn pick_log(app: AppHandle) -> Option<String> {
    let current = app.state::<App>().0.lock().unwrap().settings.log_path.clone();
    let mut dialog = app.dialog().file().set_title("Find the game's Logs\\General.log").add_filter("Log", &["log"]);
    if let Some(dir) = Path::new(&current).parent().filter(|d| d.is_dir()) {
        dialog = dialog.set_directory(dir);
    }
    dialog.blocking_pick_file().and_then(|f| f.into_path().ok()).map(|p| p.to_string_lossy().into_owned())
}

#[tauri::command]
fn open_url(app: AppHandle, url: String) -> Result<(), String> {
    if !(url.starts_with("https://") || url.starts_with("http://")) {
        return Err("not a web link".into());
    }
    app.opener().open_url(url, None::<&str>).map_err(|e| e.to_string())
}

fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            let settings = load_settings(app.handle());
            let log = LogStatus { path: settings.log_path.clone(), found: false, last_data: None };
            app.manage(App(Mutex::new(Inner { settings, log, session: None, lookups: Vec::new(), next_id: 1 })));
            tail::start(app.handle().clone());
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![snapshot, lookup, remove, set_settings, pick_log, open_url])
        .run(tauri::generate_context!())
        .expect("error while running the companion");
}
