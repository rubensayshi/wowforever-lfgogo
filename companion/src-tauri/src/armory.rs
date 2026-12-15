// Armory links, and reading a character's profile off its wowf.io page.
use regex::Regex;
use serde::Serialize;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};
use std::time::{Duration, Instant};

const FRESH: Duration = Duration::from_secs(5 * 60); // a profile is read again after this long

// ---------------------------------------------------------------------------
// Links
// ---------------------------------------------------------------------------
// Same output as JavaScript's encodeURIComponent.
pub fn encode_uri_component(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.!~*'()".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

// "Nitekitty Ontheprowl" -> "nitekitty-ontheprowl"
pub fn slug(name: &str) -> String {
    let lower = name.trim().to_lowercase();
    encode_uri_component(&lower.split_whitespace().collect::<Vec<_>>().join("-"))
}

pub fn clean_region(region: Option<&str>) -> String {
    match region {
        Some(r) if r.len() == 2 && r.bytes().all(|b| b.is_ascii_alphabetic()) => r.to_lowercase(),
        _ => "us".into(),
    }
}

#[derive(Clone, Serialize)]
pub struct Link {
    pub site: &'static str,
    pub url: String,
}

pub fn links(name: &str, region: &str) -> Vec<Link> {
    let s = slug(name);
    vec![
        Link { site: "wowf.io", url: format!("https://wowf.io/en/players/{region}/{s}") },
        Link {
            site: "Blizzard",
            url: format!("https://worldofwarcraft.blizzard.com/en-us/forever/{region}/armory/character/{s}"),
        },
    ]
}

// ---------------------------------------------------------------------------
// Parsing the page
// ---------------------------------------------------------------------------
// The page carries its data as JSON inside its scripts (Next.js "flight"
// chunks); the character sits under a "profile" key.
static FLIGHT: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r#"self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)"#).unwrap());

pub fn flight_text(html: &str) -> String {
    let mut out = String::new();
    for m in FLIGHT.captures_iter(html) {
        // not a text chunk when it does not parse
        if let Ok(s) = serde_json::from_str::<String>(&format!("\"{}\"", &m[1])) {
            out.push_str(&s);
        }
    }
    out
}

// the JSON object that follows "key": in text
pub fn object_at(text: &str, key: &str) -> Option<Value> {
    let start = text.find(&format!("\"{key}\":{{"))?;
    let from = start + key.len() + 3;
    let bytes = text.as_bytes();
    let (mut depth, mut in_string, mut i) = (0i32, false, from);
    while i < bytes.len() {
        let c = bytes[i];
        if in_string {
            if c == b'\\' {
                i += 1;
            } else if c == b'"' {
                in_string = false;
            }
        } else if c == b'"' {
            in_string = true;
        } else if c == b'{' {
            depth += 1;
        } else if c == b'}' {
            depth -= 1;
            if depth == 0 {
                return serde_json::from_str(&text[from..=i]).ok();
            }
        }
        i += 1;
    }
    None
}

// slots that can carry an enchant in this version of the game
static ENCHANTABLE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^(HEAD|SHOULDER|BACK|CHEST|WRIST|HANDS|LEGS|FEET|MAIN_HAND|TWO_HAND|OFF_HAND)$").unwrap());
static NOT_ENCHANTABLE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)shield|held in off-hand").unwrap());
static ENCHANTED: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^Enchanted:\s*").unwrap());

fn s(v: &Value) -> Option<&str> {
    v.as_str().filter(|s| !s.is_empty())
}

// a number, or an object with a numeric "value"
fn num(v: &Value) -> Option<f64> {
    v.as_f64().or_else(|| v.get("value").and_then(Value::as_f64))
}

fn or_null<T: Into<Value>>(v: Option<T>) -> Value {
    v.map(Into::into).unwrap_or(Value::Null)
}

fn arr(v: &Value) -> &[Value] {
    v.as_array().map(Vec::as_slice).unwrap_or(&[])
}

pub fn summarize(p: &Value) -> Value {
    let items: Vec<Value> = arr(&p["items"])
        .iter()
        .filter(|it| !matches!(it["slot"].as_str(), Some("SHIRT" | "TABARD")))
        .map(|it| {
            let enchant = arr(&it["enchants"])
                .iter()
                .map(|e| ENCHANTED.replace(&e.as_str().map(String::from).unwrap_or_else(|| e.to_string()), "").into_owned())
                .collect::<Vec<_>>()
                .join(", ");
            let lines = if it["lines"].is_null() { "\"\"".to_string() } else { it["lines"].to_string() };
            json!({
                "slot": s(&it["slotName"]).or(s(&it["slot"])),
                "name": it["name"],
                "quality": it["quality"],
                "itemLevel": it["itemLevel"],
                "enchant": if enchant.is_empty() { Value::Null } else { enchant.into() },
                "enchantable": ENCHANTABLE.is_match(it["slot"].as_str().unwrap_or("")) && !NOT_ENCHANTABLE.is_match(&lines),
            })
        })
        .collect();

    let quality = |it: &Value| it["quality"].as_f64();
    let count = |q: f64| items.iter().filter(|it| quality(it) == Some(q)).count();
    let has_enchant = |it: &Value| !it["enchant"].is_null();

    let trees: Vec<(Value, f64)> =
        arr(&p["trees"]).iter().map(|t| (t["name"].clone(), t["points"].as_f64().unwrap_or(0.0))).collect();
    // the tree with the most points, none when every tree is empty
    let mut main: Option<&(Value, f64)> = None;
    for t in &trees {
        if t.1 > main.map_or(0.0, |m| m.1) {
            main = Some(t);
        }
    }
    let points = |n: f64| if n.fract() == 0.0 { format!("{}", n as i64) } else { n.to_string() };

    let v = &p["stats"]["values"];
    let full_name = [s(&p["name"]), s(&p["surname"])].into_iter().flatten().collect::<Vec<_>>().join(" ");
    let pvp = &p["pvp"];
    let logs = match (s(&p["region"]), s(&p["ruleset"]), s(&p["name"])) {
        (Some(region), Some(ruleset), Some(_)) => Value::from(format!(
            "https://forever.warcraftlogs.com/character/{region}/{}/{}",
            encode_uri_component(&ruleset.to_lowercase()),
            encode_uri_component(&full_name.to_lowercase())
        )),
        _ => Value::Null,
    };

    json!({
        "name": full_name,
        "level": p["level"],
        "race": p["raceName"],
        "className": p["className"],
        "classId": p["classId"].as_str().unwrap_or("").to_uppercase(),
        "faction": p["faction"],
        "guild": or_null(s(&p["guild"])),
        "ruleset": or_null(s(&p["ruleset"])),
        "avatar": or_null(s(&p["avatar"])),
        "itemLevel": or_null(p["itemLevel"].as_f64()),
        "quality": {
            "legendary": count(5.0), "epic": count(4.0), "rare": count(3.0), "uncommon": count(2.0),
            "other": items.iter().filter(|it| !quality(it).is_some_and(|q| q >= 2.0)).count(),
        },
        "enchants": {
            "have": items.iter().filter(|it| has_enchant(it)).count(),
            "of": items.iter().filter(|it| it["enchantable"] == true || has_enchant(it)).count(),
        },
        "items": items.clone(),
        "talents": if trees.is_empty() { Value::Null } else { json!({
            "split": trees.iter().map(|t| points(t.1)).collect::<Vec<_>>().join("/"),
            "main": main.map_or(Value::Null, |m| m.0.clone()),
        })},
        "professions": arr(&p["professions"]).iter()
            .filter(|x| !x["secondary"].as_bool().unwrap_or(false))
            .map(|x| json!({ "name": x["name"], "skill": x["skill"] }))
            .collect::<Vec<_>>(),
        "pvp": if pvp.is_object() { json!({
            "rank": or_null(s(&pvp["rankName"])),
            "kills": if !pvp["kills"].is_null() { pvp["kills"].clone() } else { pvp["stats"]["honorableKills"].clone() },
        })} else { Value::Null },
        "health": or_null(num(&v["health"])),
        "mana": or_null(num(&v["mana"]).or_else(|| num(&v["power"]))),
        "armor": or_null(num(&v["armor"])),
        "achievements": p["achievements"]["count"],
        "recent": arr(&p["achievements"]["recent"]).iter().take(4).map(|a| a["name"].clone()).collect::<Vec<_>>(),
        // the armory has no raid progress per character; Warcraft Logs does
        "logs": logs,
        "lastLogin": p["lastLogin"],
    })
}

// ---------------------------------------------------------------------------
// Fetching
// ---------------------------------------------------------------------------
static CLIENT: LazyLock<reqwest::Client> = LazyLock::new(|| {
    reqwest::Client::builder()
        .timeout(Duration::from_secs(10))
        .user_agent("Mozilla/5.0 (lfgbuddy-companion)")
        .build()
        .expect("http client")
});
static CACHE: LazyLock<Mutex<HashMap<String, (Instant, Value)>>> = LazyLock::new(Default::default);

fn describe(err: &reqwest::Error) -> String {
    if err.is_timeout() {
        "timed out".into()
    } else if err.is_connect() {
        "could not connect".into()
    } else {
        // the root cause reads better than reqwest's wrapper
        let mut source: &dyn std::error::Error = err;
        while let Some(next) = source.source() {
            source = next;
        }
        source.to_string()
    }
}

// { status, error, profile, missing? } as the page expects it
pub async fn read_profile(url: &str) -> Value {
    if let Some((at, result)) = CACHE.lock().unwrap().get(url) {
        if at.elapsed() < FRESH {
            return result.clone();
        }
    }
    let mut result = json!({ "status": null, "error": null, "profile": null });
    match CLIENT.get(url).header("accept", "text/html").send().await {
        Ok(res) => {
            result["status"] = res.status().as_u16().into();
            if res.status().is_success() {
                match res.text().await {
                    Ok(html) => match object_at(&flight_text(&html), "profile") {
                        Some(p) if s(&p["name"]).is_some() => result["profile"] = summarize(&p),
                        // an unknown name still answers 200, without a profile
                        _ => result["missing"] = true.into(),
                    },
                    Err(err) => result["error"] = describe(&err).into(),
                }
            }
        }
        Err(err) => result["error"] = describe(&err).into(),
    }
    if !result["profile"].is_null() {
        CACHE.lock().unwrap().insert(url.to_string(), (Instant::now(), result.clone()));
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn slugs_like_the_site() {
        assert_eq!(slug("  Nitekitty   Ontheprowl "), "nitekitty-ontheprowl");
        assert_eq!(slug("Zoë"), "zo%C3%AB");
        assert_eq!(clean_region(Some("EU")), "eu");
        assert_eq!(clean_region(Some("eu1")), "us");
        assert_eq!(clean_region(None), "us");
    }

    #[test]
    fn reads_profile_from_flight_chunks() {
        let inner = r#"{"x":1,"profile":{"name":"Nite","surname":"Kitty","level":60,"classId":"druid","itemLevel":61.25,
            "region":"eu","ruleset":"Hardcore","guild":"","items":[
              {"slot":"HEAD","slotName":"Head","name":"Helm","quality":4,"itemLevel":66,"enchants":["Enchanted: +8 Stamina"]},
              {"slot":"OFF_HAND","name":"Shield","quality":3,"itemLevel":60,"lines":["Shield"]},
              {"slot":"SHIRT","name":"Shirt","quality":1},
              {"slot":"FEET","name":"Boots","quality":1,"itemLevel":5}],
            "trees":[{"name":"Balance","points":0},{"name":"Feral","points":31},{"name":"Resto","points":20}],
            "stats":{"values":{"health":4000,"power":{"value":3000}}},
            "pvp":{"stats":{"honorableKills":12}},
            "text":"a } brace \" in a string"}}"#;
        // the page splits the text over several pushes, each escaped as a JS string
        let push = |part: &str| format!("<script>self.__next_f.push([1,{}])</script>", serde_json::to_string(part).unwrap());
        let (a, b) = inner.split_at(40);
        let html = format!("{}<script>self.__next_f.push([0])</script>{}", push(a), push(b));

        let p = summarize(&object_at(&flight_text(&html), "profile").unwrap());
        assert_eq!(p["name"], "Nite Kitty");
        assert_eq!(p["classId"], "DRUID");
        assert_eq!(p["guild"], Value::Null);
        assert_eq!(p["items"].as_array().unwrap().len(), 3);
        assert_eq!(p["items"][0]["slot"], "Head");
        assert_eq!(p["items"][0]["enchant"], "+8 Stamina");
        assert_eq!(p["items"][1]["enchantable"], false);
        assert_eq!(p["quality"], json!({"legendary":0,"epic":1,"rare":1,"uncommon":0,"other":1}));
        assert_eq!(p["enchants"], json!({"have":1,"of":2}));
        assert_eq!(p["talents"], json!({"split":"0/31/20","main":"Feral"}));
        assert_eq!(p["mana"], 3000.0);
        assert_eq!(p["pvp"]["kills"], 12);
        assert_eq!(p["logs"], "https://forever.warcraftlogs.com/character/eu/hardcore/nite%20kitty");
    }
}
