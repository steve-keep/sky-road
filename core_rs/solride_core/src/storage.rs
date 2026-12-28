//! Persists `rider_prefs`, `ride_sessions`, `segment_efforts`, and `challenge_progress`
//! to SQLite (`rusqlite` bundled, gated behind the `sqlite` Cargo feature) or JSON
//! in app-private storage.
