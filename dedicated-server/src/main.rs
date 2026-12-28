use lightforge_server::{config, room, start};
use std::{io, path::PathBuf, process::ExitCode};

const HELP: &str = "lightforge-server [--data DIR] [--port N] [--local]
  --data DIR   where config.json and match history live (default: ./lightforge-data)
  --port N     use this port instead of the configured one
  --with-parent  stop when standard input closes, so a launcher cannot leave this running
  --local      accept connections from this computer only
Set LIGHTFORGE_ADMIN_KEY to use the /admin API; otherwise a random, unprinted key locks it.";

#[tokio::main]
async fn main() -> ExitCode {
    match run().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) if e.kind() == io::ErrorKind::AddrInUse => { eprintln!("That port is already in use. Close the other program or choose another port with --port."); ExitCode::from(3) }
        Err(e) => { eprintln!("Could not start: {e}"); ExitCode::FAILURE }
    }
}
async fn run() -> io::Result<()> {
    let bad = |m: &str| io::Error::new(io::ErrorKind::InvalidInput, m.to_string());
    let (mut data, mut port, mut local, mut parent) = (PathBuf::from("lightforge-data"), None, false, false);
    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        match a.as_str() {
            "--data" => data = args.next().ok_or_else(|| bad("--data needs a folder"))?.into(),
            "--port" => port = Some(args.next().and_then(|p| p.parse().ok()).ok_or_else(|| bad("--port needs a number from 0 to 65535"))?),
            "--local" => local = true,
            "--with-parent" => parent = true,
            "--help" | "-h" => { println!("{HELP}"); return Ok(()); }
            x => return Err(bad(&format!("Unknown option {x}. Try --help."))),
        }
    }
    std::fs::create_dir_all(&data)?;
    let mut cfg = config::load(&data.join("config.json"))?;
    if let Some(p) = port { cfg.port = p; }
    if local { cfg.lan = false; }
    let key = std::env::var("LIGHTFORGE_ADMIN_KEY").ok().filter(|k| k.len() >= 16).unwrap_or_else(|| room::secret(24));
    let s = start(cfg, Some(data), key).await?;
    if parent {
        let app = s.app.clone();
        std::thread::spawn(move || { let _ = io::copy(&mut io::stdin(), &mut io::sink()); app.shutdown(); });
    }
    tokio::select! { _ = tokio::signal::ctrl_c() => s.app.shutdown(), _ = s.stopped() => {} }
    s.wait().await;
    Ok(())
}
