import { Play, Square } from "lucide-react";
import { useCallback, useEffect, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import { app, clock, type Config, type Line, server, type Status } from "./api";
import apzx from "./art/apzx.webp";
import logo from "./art/lightforge.webp";
import * as P from "./pages";
import "./styles.css";
import { Host } from "./ui";

const PAGES = [
  ["Overview", P.Overview], ["Players", P.Players], ["Rooms", P.Rooms], ["Game modes", P.Modes], ["Maps", P.Maps], ["Network", P.NetworkPage],
  ["Configuration", P.Configuration], ["Server", P.ServerPage], ["History", P.History], ["Console", P.Console], ["Updates", P.Updates], ["About", P.About],
] as const;

function App() {
  const [page, go] = useState<string>("Overview");
  const [running, setRunning] = useState(false);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<Status | null>(null);
  const [lines, setLines] = useState<Line[]>([]);
  const [config, setConfig] = useState<Config | null>(null);
  const [crashed, setCrashed] = useState<string | null>(null);
  const [toast, setToast] = useState<{ text: string; bad: boolean } | null>(null);
  const last = useRef(0);
  const session = useRef(0);

  const reload = useCallback(async () => setConfig(await app<Config>("config_get")), []);
  const act = useCallback(async (f: () => Promise<unknown>, done?: string) => {
    setBusy(true);
    try { await f(); if (done) setToast({ text: done, bad: false }); return true; }
    catch (e) { setToast({ text: String(e), bad: true }); return false; }
    finally { setBusy(false); }
  }, []);

  useEffect(() => { reload().catch(e => setToast({ text: String(e), bad: true })); app<{ theme: string }>("prefs_get").then(p => { document.documentElement.dataset.theme = p.theme; }); }, [reload]);
  useEffect(() => { if (!toast) return; const t = setTimeout(() => setToast(null), toast.bad ? 7000 : 2600); return () => clearTimeout(t); }, [toast]);
  useEffect(() => {
    let live = true;
    const poll = async () => {
      const s = await app<{ running: boolean; run: number; message: string | null }>("server_state").catch(() => null);
      if (!live) return;
      if (s) {
        setRunning(s.running); setCrashed(s.message);
        if (s.run !== session.current) { session.current = s.run; last.current = 0; setLines([]); }
        if (s.running) {
          try {
            const [st, ln] = await Promise.all([server<Status>("GET", "/admin/status"), server<Line[]>("GET", `/admin/logs?after=${last.current}`)]);
            if (!live) return;
            setStatus(st);
            const fresh = ln.filter(l => l.seq > last.current);
            if (fresh.length) { last.current = fresh[fresh.length - 1].seq; setLines(o => [...o, ...fresh].slice(-2000)); }
          } catch { /* starting or stopping; the next poll settles it */ }
        } else setStatus(null);
      }
      if (live) setTimeout(poll, 1000);
    };
    poll();
    return () => { live = false; };
  }, []);

  const View = PAGES.find(p => p[0] === page)![1];
  const players = status?.rooms.reduce((n, r) => n + r.players.filter(p => p.connected).length, 0) ?? 0;
  return <Host.Provider value={{ running, busy, status, lines, config, crashed, act, reload, go }}>
    <div className="sky" />
    <div className="relative grid h-full grid-cols-[232px_minmax(0,1fr)]">
      <nav className="rail flex min-h-0 flex-col overflow-y-auto">
        <img src={logo} alt="LIGHTFORGE" className="mx-auto mb-4 mt-5 w-[208px] shrink-0" />
        {PAGES.map(([name]) => <button key={name} onClick={() => go(name)} aria-current={page === name ? "page" : undefined}>{name}</button>)}
        <div className="mt-auto px-5 pb-5 pt-4">
          <div className={`num text-[26px] leading-none ${running ? "" : "text-mist"}`}>{running ? "Online" : "Offline"}</div>
          <div className="mb-3 mt-1 text-[13px] text-mist">{status ? `${players} connected, up ${clock(status.uptime)}` : running ? "Connecting" : "Friends cannot join yet"}</div>
          {running ? <button className="btn stop w-full" disabled={busy} onClick={() => act(() => app("server_stop"), "Server stopped")}><Square size={14} />Stop</button>
            : <button className="btn main w-full" disabled={busy} onClick={() => act(() => app("server_start"), "Server started")}><Play size={14} />Start server</button>}
          <img src={apzx} alt="APZX CORE" className="mx-auto mt-4 w-24 opacity-80" />
        </div>
      </nav>
      <main className="min-h-0 overflow-y-auto px-7 py-6" key={page}><View /></main>
    </div>
    {toast && <div role="status" className={`glass fixed bottom-6 right-6 max-w-md px-5 py-3 font-medium ${toast.bad ? "text-[#ffc3b6]" : ""}`} style={{ background: "#1b1011" }}>{toast.text}</div>}
  </Host.Provider>;
}
createRoot(document.getElementById("root")!).render(<App />);
