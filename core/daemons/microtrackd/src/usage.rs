//! Tiempo de pantalla por aplicación (SQLite). Un contador por (día, hora, clase de ventana).
use rusqlite::{params, Connection};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::path::Path;

pub struct Usage {
    db: Connection,
    /// Segundos pendientes de volcar: (día, hora, clase) -> s.
    pending: HashMap<(String, u8, String), u32>,
}

impl Usage {
    pub fn open(path: &Path) -> rusqlite::Result<Self> {
        if let Some(p) = path.parent() { let _ = std::fs::create_dir_all(p); }
        Self::from_conn(Connection::open(path)?)
    }
    pub fn from_conn(db: Connection) -> rusqlite::Result<Self> {
        db.execute_batch(
            "CREATE TABLE IF NOT EXISTS usage(day TEXT NOT NULL, hour INTEGER NOT NULL, app TEXT NOT NULL,
               secs INTEGER NOT NULL, PRIMARY KEY(day,hour,app));
             CREATE INDEX IF NOT EXISTS usage_day ON usage(day);",
        )?;
        Ok(Self { db, pending: HashMap::new() })
    }
    /// Suma `secs` a la aplicación (clase vacía = nada que contar).
    pub fn tick(&mut self, day: &str, hour: u8, app: &str, secs: u32) {
        if app.is_empty() || secs == 0 { return; }
        *self.pending.entry((day.to_string(), hour, app.to_string())).or_insert(0) += secs;
    }
    pub fn flush(&mut self) -> rusqlite::Result<()> {
        if self.pending.is_empty() { return Ok(()); }
        let tx = self.db.transaction()?;
        for ((d, h, a), s) in self.pending.drain() {
            tx.execute(
                "INSERT INTO usage(day,hour,app,secs) VALUES(?1,?2,?3,?4)
                 ON CONFLICT(day,hour,app) DO UPDATE SET secs = secs + excluded.secs",
                params![d, h, a, s],
            )?;
        }
        tx.commit()
    }
    /// Un día: total, por app (desc) y por hora.
    pub fn day(&mut self, day: &str) -> rusqlite::Result<Value> {
        self.flush()?;
        let mut st = self.db.prepare("SELECT app, SUM(secs) FROM usage WHERE day=?1 GROUP BY app ORDER BY 2 DESC")?;
        let apps: Vec<Value> = st.query_map([day], |r| Ok(json!({"app": r.get::<_, String>(0)?, "secs": r.get::<_, i64>(1)?})))?
            .flatten().collect();
        let mut hours = vec![0i64; 24];
        let mut st = self.db.prepare("SELECT hour, SUM(secs) FROM usage WHERE day=?1 GROUP BY hour")?;
        for row in st.query_map([day], |r| Ok((r.get::<_, usize>(0)?, r.get::<_, i64>(1)?)))?.flatten() {
            if row.0 < 24 { hours[row.0] = row.1; }
        }
        let total: i64 = hours.iter().sum();
        Ok(json!({"ev":"usage","day":day,"total":total,"apps":apps,"hours":hours}))
    }
    /// Totales diarios entre dos días ISO (inclusive), para barras semanales y mapa de calor.
    pub fn range(&mut self, from: &str, to: &str) -> rusqlite::Result<Value> {
        self.flush()?;
        let mut st = self.db.prepare("SELECT day, SUM(secs) FROM usage WHERE day>=?1 AND day<=?2 GROUP BY day ORDER BY day")?;
        let days: Vec<Value> = st.query_map([from, to], |r| Ok(json!({"day": r.get::<_, String>(0)?, "secs": r.get::<_, i64>(1)?})))?
            .flatten().collect();
        let mut st = self.db.prepare("SELECT day, hour, SUM(secs) FROM usage WHERE day>=?1 AND day<=?2 GROUP BY day, hour")?;
        let cells: Vec<Value> = st.query_map([from, to], |r| Ok(json!([r.get::<_, String>(0)?, r.get::<_, i64>(1)?, r.get::<_, i64>(2)?])))?
            .flatten().collect();
        Ok(json!({"ev":"usage_range","from":from,"to":to,"days":days,"cells":cells}))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn mem() -> Usage { Usage::from_conn(Connection::open_in_memory().unwrap()).unwrap() }
    #[test]
    fn accumulates_and_queries() {
        let mut u = mem();
        u.tick("2026-03-28", 9, "firefox", 60);
        u.tick("2026-03-28", 9, "firefox", 30);
        u.tick("2026-03-28", 10, "kitty", 20);
        u.tick("2026-03-28", 10, "", 99); // ignorado
        let d = u.day("2026-03-28").unwrap();
        assert_eq!(d["total"], 110);
        assert_eq!(d["apps"][0]["app"], "firefox");
        assert_eq!(d["apps"][0]["secs"], 90);
        assert_eq!(d["hours"][10], 20);
    }
    #[test]
    fn flush_merges() {
        let mut u = mem();
        u.tick("2026-03-28", 1, "a", 5); u.flush().unwrap();
        u.tick("2026-03-28", 1, "a", 7);
        assert_eq!(u.day("2026-03-28").unwrap()["total"], 12);
    }
    #[test]
    fn range_totals() {
        let mut u = mem();
        u.tick("2026-03-27", 1, "a", 10); u.tick("2026-03-28", 2, "a", 20); u.tick("2026-04-30", 2, "a", 5);
        let r = u.range("2026-03-27", "2026-03-31").unwrap();
        assert_eq!(r["days"].as_array().unwrap().len(), 2);
        assert_eq!(r["cells"].as_array().unwrap().len(), 2);
    }
}
