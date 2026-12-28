import { Play, Plus, RotateCw, ShieldCheck, Square, Trash2, UserX } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { app, clock, type Config, label, MAPS, type Match, MODES, type Prefs, type Room, server, type Settings, SKILLS, type Veteran, when } from "./api";
import { CopyRow, Empty, Field, Page, Panel, Toggle, Trace, useHost } from "./ui";

const HOW: Record<string, string> = {
  team_deathmatch: "Azure against Ember, four on each side. Bots fill empty places.",
  free_for_all: "Everyone for themselves. First to the score limit, or the leader when time runs out.",
  core_rush: "Grab the energy core and keep hold of it. You score every second you carry it, but you move slower.",
  king_of_the_arena: "Hold the centre alone to score. Nobody scores while it is contested.",
  survival: "Ten waves of rogue drones, together. The run ends if every player is down at once.",
  infection: "One drone turns. Its touch converts others. Survivors win if anyone lasts until time is up.",
  battle_royale: "One life. Jump from the plane, land by parachute, find weapons and beat the closing zone on a 200 m island. Last one standing wins. Best with 11 to 23 bots.",
  reactor_defense: "Eight waves head for the reactor in the centre. Keep it standing.",
};
const LOOK: Record<string, [string, string, string]> = {
  neon_city: ["Tall blocks and long streets between them.", "#e069b8", "#4fb6ff"], quantum_reactor: ["Angled barriers circling an exposed middle.", "#69e0d2", "#5b7cff"],
  void_station: ["Open deck with a few long walls. Good for snipers.", "#8f86ff", "#c9d2ff"], cyber_underground: ["Tight tunnels and blind corners.", "#ffb45e", "#e0598b"],
  alien_frontier: ["Scattered pillars and many small routes.", "#93dd6c", "#b06cff"], energy_laboratory: ["Low L-shaped cover around the test floor.", "#ffe07a", "#6bd3ff"],
};
const first = (r?: Room[]) => r?.[0];

function SettingsForm({ value, onChange }: { value: Settings; onChange: (s: Settings) => void }) {
  const set = (k: keyof Settings) => (e: { target: { value: string } }) => onChange({ ...value, [k]: typeof value[k] === "number" ? Number(e.target.value) : e.target.value });
  const pick = (k: "mode" | "map" | "difficulty", list: readonly string[]) => <select value={value[k]} onChange={set(k)}>{list.map(x => <option key={x} value={x}>{label(x)}</option>)}</select>;
  const num = (k: "bots" | "max_players" | "time_limit" | "score_limit", min: number, max: number) => <input type="number" min={min} max={max} value={value[k]} onChange={set(k)} />;
  return <div className="grid grid-cols-2 gap-4 xl:grid-cols-3">
    <Field label="Game mode">{pick("mode", MODES)}</Field><Field label="Map">{pick("map", MAPS)}</Field><Field label="Bot difficulty">{pick("difficulty", SKILLS)}</Field>
    <Field label="Player limit">{num("max_players", 1, 16)}</Field><Field label="Bots">{num("bots", 0, 24)}</Field><Field label="Match length (seconds)">{num("time_limit", 30, 3600)}</Field><Field label="Score limit">{num("score_limit", 1, 999)}</Field>
  </div>;
}

function QuickJoin({ room }: { room: Room }) {
  const { status } = useHost();
  const [qr, setQr] = useState<{ svg: string; link: string; expires: number } | null>(null);
  const [error, setError] = useState("");
  const [now, tick] = useState(Date.now());
  const make = () => app<{ svg: string; link: string; expires: number }>("invite", { room: room.id }).then(q => { setQr(q); setError(""); }).catch(e => setError(String(e)));
  useEffect(() => { make(); }, [room.id]);
  useEffect(() => { const t = setInterval(() => tick(Date.now()), 1000); return () => clearInterval(t); }, []);
  useEffect(() => { if (qr && now > qr.expires - 15000) make(); }, [now, qr]);
  return <Panel title="Quick join" side={<button className="btn" onClick={make}><RotateCw size={14} />New code</button>}>
    <div className="grid place-items-center">{qr ? <img alt="QR code to join this room" className="w-full max-w-60 rounded-2xl bg-white p-3" src={`data:image/svg+xml;utf8,${encodeURIComponent(qr.svg)}`} /> : <Empty>{error || "Creating an invite"}</Empty>}</div>
    {qr && <p className="mt-3 text-center text-[13px] text-mist">Renews in {clock(Math.max(0, (qr.expires - now) / 1000))}</p>}
    <div className="mt-3 divide-y divide-white/8">
      <CopyRow label="Address" value={status?.addresses[0] ?? "127.0.0.1"} /><CopyRow label="Port" value={String(status?.port ?? "")} /><CopyRow label="Room" value={room.id} /><CopyRow label="Join code" value={room.code} />{qr && <CopyRow label="Join link" value={qr.link} />}
    </div>
    <p className="mt-3 text-[13px] text-mist">Put every phone on this computer's Wi-Fi, open LIGHTFORGE, then scan this or enter the address, port and join code.</p>
  </Panel>;
}

export function Overview() {
  const { running, status, lines, busy, act, crashed, go } = useHost();
  const [hist, setHist] = useState<{ cpu: number[]; ram: number[] }>({ cpu: [], ram: [] });
  useEffect(() => { if (status) setHist(h => ({ cpu: [...h.cpu, status.cpu].slice(-60), ram: [...h.ram, status.ram / 1048576].slice(-60) })); else setHist({ cpu: [], ram: [] }); }, [status]);
  const room = first(status?.rooms);
  if (!running || !status || !room) return <Page title="Host a game from this computer" note="Start the server, then friends on the same Wi-Fi can scan the code and join. Nothing leaves your network.">
    {crashed && <Panel title="The server stopped"><p className="text text-[#ffc3b6]">{crashed}</p></Panel>}
    <Panel><div className="grid place-items-center gap-5 py-16 text-center">
      <button className="btn main num min-h-14! px-9! text-[17px]" disabled={busy || running} onClick={() => act(() => app("server_start"), "Server started")}><Play size={19} />{running ? "Starting" : "Start server"}</button>
      <button className="text-mist underline decoration-white/25 underline-offset-4 hover:text-white" onClick={() => go("Configuration")}>Change the mode, map or port first</button>
    </div></Panel>
  </Page>;
  const online = room.players.filter(p => p.connected);
  return <Page title={room.in_match ? `${label(room.settings.mode)} in progress` : online.length ? "Lobby is open" : "Waiting for players"} note={`${status.name} at ${status.addresses[0] ?? "127.0.0.1"}:${status.port}`}
    side={room.in_match ? <button className="btn stop" disabled={busy} onClick={() => act(() => server("POST", `/admin/rooms/${room.id}/stop`), "Match ended")}><Square size={14} />End match</button>
      : <button className="btn main" disabled={busy || !online.length} onClick={() => act(() => server("POST", `/admin/rooms/${room.id}/start`), "Match started")}><Play size={14} />Start match</button>}>
    <div className="grid grid-cols-[minmax(0,1fr)_310px] items-start gap-4">
      <div className="grid gap-4">
        <div className="grid grid-cols-3 gap-4">
          <Panel><div className="text-mist">Players</div><div className="num mt-1 text-3xl font-semibold">{online.length}<span className="text-lg text-mist"> of {room.settings.max_players}</span></div><div className="mt-3 text-[13px] text-mist">{room.in_match ? `Match time ${clock(room.match_seconds ?? 0)}` : `${online.filter(p => p.ready).length} ready`}</div></Panel>
          <Panel><div className="text-mist">Processor</div><div className="num mt-1 text-3xl font-semibold">{status.cpu.toFixed(1)}%</div><Trace data={hist.cpu} max={Math.max(5, ...hist.cpu)} /></Panel>
          <Panel><div className="text-mist">Memory</div><div className="num mt-1 text-3xl font-semibold">{(status.ram / 1048576).toFixed(0)}<span className="text-lg text-mist"> MB</span></div><Trace data={hist.ram} max={Math.max(40, ...hist.ram)} /></Panel>
        </div>
        <Panel title={`Room ${room.id}`} side={<span className="text-mist">{label(room.settings.mode)}, {label(room.settings.map)}, {room.settings.bots} bots</span>}><PlayerTable room={room} /></Panel>
        <Panel title="Latest events" side={<button className="text-mist hover:text-white" onClick={() => go("Console")}>Open console</button>}>
          <ul className="space-y-1.5">{lines.slice(-6).reverse().map(l => <li key={l.seq} className="flex gap-3"><time className="num w-16 shrink-0 text-mist">{new Date(l.time).toLocaleTimeString([], { hour12: false })}</time><span className={l.level === "info" ? "" : "text-ember"}>{l.text}</span></li>)}</ul>
        </Panel>
      </div>
      <QuickJoin room={room} />
    </div>
  </Page>;
}

function PlayerTable({ room }: { room: Room }) {
  const { act } = useHost();
  if (!room.players.length) return <Empty>No one has joined yet. Scan the code with a phone to be first.</Empty>;
  return <table className="w-full text-left"><thead className="text-[13px] text-mist"><tr>{["Player", "Team", "Status", "Ping", "K / D / A", "Joined", ""].map(h => <th key={h} className="pb-2 font-medium">{h}</th>)}</tr></thead>
    <tbody>{room.players.map(p => <tr key={p.id} className="border-t border-white/8"><td className="py-2.5 font-semibold">{p.name} <span className="font-normal text-mist">#{p.id}</span></td>
      <td>{["", "Azure", "Ember"][p.team]}</td><td>{!p.connected ? <span className="text-ember">Reconnecting</span> : room.in_match ? "Playing" : p.ready ? <span className="text-leaf">Ready</span> : "In lobby"}{p.calibrated && <span className="text-mist">, aligned</span>}</td>
      <td className={p.ping_ms > 120 ? "text-ember" : ""}>{p.connected ? `${p.ping_ms} ms` : ""}</td><td>{p.kills === null ? "" : `${p.kills} / ${p.deaths} / ${p.assists}`}</td><td className="text-mist">{new Date(p.joined).toLocaleTimeString([], { timeStyle: "short" })}</td>
      <td className="text-right"><button className="btn" aria-label={`Remove ${p.name}`} title="Remove from room" onClick={() => act(() => server("DELETE", `/admin/rooms/${room.id}/players/${p.id}`), `${p.name} removed`)}><UserX size={15} /></button></td></tr>)}</tbody></table>;
}

export function Players() {
  const { status } = useHost();
  return <Page title="Players" note="Everyone currently holding a seat. A dropped player keeps theirs for 60 seconds.">
    {status ? status.rooms.map(r => <Panel key={r.id} title={`Room ${r.id}`}><PlayerTable room={r} /></Panel>) : <Panel><Empty>Start the server to see players.</Empty></Panel>}
  </Page>;
}

export function Rooms() {
  const { status, config, act } = useHost();
  const [edit, setEdit] = useState<{ id: string | null; s: Settings } | null>(null);
  const save = async () => { if (edit && await act(() => edit.id ? server("PATCH", `/admin/rooms/${edit.id}`, edit.s) : server("POST", "/admin/rooms", edit.s), edit.id ? "Room updated. Changes apply to the next match." : "Room created")) setEdit(null); };
  return <Page title="Rooms" note="Each room runs its own match with its own code." side={<button className="btn main" disabled={!status || !config} onClick={() => setEdit({ id: null, s: { ...config!.room } })}><Plus size={15} />New room</button>}>
    {edit && <Panel title={edit.id ? `Edit room ${edit.id}` : "New room"}><SettingsForm value={edit.s} onChange={s => setEdit({ ...edit, s })} /><div className="mt-5 flex gap-2"><button className="btn main" onClick={save}>{edit.id ? "Save" : "Create room"}</button><button className="btn" onClick={() => setEdit(null)}>Cancel</button></div></Panel>}
    {!status && <Panel><Empty>Start the server to manage rooms.</Empty></Panel>}
    {status?.rooms.map(r => <Panel key={r.id} title={`Room ${r.id}`} side={<div className="flex gap-2">
      {r.in_match ? <button className="btn stop" onClick={() => act(() => server("POST", `/admin/rooms/${r.id}/stop`), "Match ended")}>End match</button> : <button className="btn main" disabled={!r.players.some(p => p.connected)} onClick={() => act(() => server("POST", `/admin/rooms/${r.id}/start`), "Match started")}>Start match</button>}
      <button className="btn" onClick={() => setEdit({ id: r.id, s: r.settings })}>Edit</button><button className="btn stop" aria-label="Close room" title="Close room" onClick={() => act(() => server("DELETE", `/admin/rooms/${r.id}`), "Room closed")}><Trash2 size={15} /></button></div>}>
      <p className="text-mist">{label(r.settings.mode)} on {label(r.settings.map)}. {r.players.length} of {r.settings.max_players} players, {r.settings.bots} {label(r.settings.difficulty).toLowerCase()} bots. Join code <b className="text text-white">{r.code}</b></p></Panel>)}
  </Page>;
}

/** Applies a choice to the first room and remembers it for the next start. */
function useChoose() {
  const { status, config, act, reload } = useHost();
  const room = first(status?.rooms);
  const current = room?.settings ?? config?.room;
  return { current, choose: (patch: Partial<Settings>, text: string) => act(async () => {
    if (!config) return;
    await app("config_set", { config: { ...config, room: { ...config.room, ...patch } } });
    if (room) await server("PATCH", `/admin/rooms/${room.id}`, { ...room.settings, ...patch });
    await reload();
  }, text) };
}
export function Modes() {
  const { current, choose } = useChoose();
  return <Page title="Game modes" note="Your choice applies to the main room's next match.">
    <div className="grid grid-cols-2 gap-4 xl:grid-cols-3">{MODES.map(m => <button key={m} aria-pressed={current?.mode === m} onClick={() => choose({ mode: m }, `${label(m)} selected`)} className={`glass p-5 text-left hover:bg-white/10 ${current?.mode === m ? "border-ion!" : ""}`}>
      <h2 className="text-[17px]!">{label(m)}</h2><p className="mt-2 text-mist">{HOW[m]}</p></button>)}</div></Page>;
}
export function Maps() {
  const { current, choose } = useChoose();
  const [walls, setWalls] = useState<Record<string, { x: number; y: number; hx: number; hy: number }[]>>({});
  useEffect(() => { app<typeof walls>("map_layouts").then(setWalls); }, []);
  return <Page title="Maps" note="Drawn from the same layouts the server uses for collision.">
    <div className="grid grid-cols-2 gap-4 xl:grid-cols-3">{MAPS.map(m => { const [text, a, b] = LOOK[m]; return <button key={m} aria-pressed={current?.map === m} onClick={() => choose({ map: m }, `${label(m)} selected`)} className={`glass overflow-hidden text-left hover:bg-white/10 ${current?.map === m ? "border-ion!" : ""}`}>
      <svg viewBox="-20 -13 40 26" className="block w-full" style={{ background: "#070914" }} aria-hidden><circle r="3.5" fill={`${b}33`} stroke={b} strokeWidth=".2" />
        {walls[m]?.map((w, i) => <g key={i}><rect x={w.x - w.hx + .5} y={w.y - w.hy + .6} width={w.hx * 2} height={w.hy * 2} fill="#000" /><rect x={w.x - w.hx} y={w.y - w.hy} width={w.hx * 2} height={w.hy * 2} rx=".25" fill={a} /></g>)}</svg>
      <div className="p-5"><h2 className="text-[17px]!">{label(m)}</h2><p className="mt-1 text-mist">{text}</p></div></button>; })}</div></Page>;
}

export function History() {
  const { running } = useHost();
  const [h, set] = useState<{ matches: Match[]; players: Veteran[] } | null>(null);
  useEffect(() => { if (running) server<typeof h>("GET", "/admin/history").then(set).catch(() => set(null)); }, [running]);
  return <Page title="History" note="Saved on this computer only.">
    {!running ? <Panel><Empty>Start the server to read its history.</Empty></Panel> : <>
      <Panel title="Matches">{h?.matches.length ? <table className="w-full text-left"><tbody>{h.matches.map((m, i) => <tr key={i} className="border-t border-white/8 first:border-0"><td className="py-2.5 font-semibold">{label(m.mode)}</td><td>{label(m.map)}</td><td>{m.winner}</td><td className="text-mist">{clock(m.seconds)}</td><td className="text-mist">{when(m.ended)}</td></tr>)}</tbody></table> : <Empty>Finished matches appear here.</Empty>}</Panel>
      <Panel title="Players">{h?.players.length ? <table className="w-full text-left"><thead className="text-[13px] text-mist"><tr>{["Name", "Matches", "Wins", "Kills", "Deaths", "Assists", "Last seen"].map(t => <th key={t} className="pb-2 font-medium">{t}</th>)}</tr></thead><tbody>{h.players.map(p => <tr key={p.name} className="border-t border-white/8"><td className="py-2.5 font-semibold">{p.name}</td><td>{p.matches}</td><td>{p.wins}</td><td>{p.kills}</td><td>{p.deaths}</td><td>{p.assists}</td><td className="text-mist">{when(p.last_seen)}</td></tr>)}</tbody></table> : <Empty>Players appear here after their first finished match.</Empty>}</Panel></>}
  </Page>;
}

function usePrefs() {
  const { act } = useHost();
  const [prefs, set] = useState<Prefs | null>(null);
  useEffect(() => { app<Prefs>("prefs_get").then(set); }, []);
  return { prefs, change: (p: Partial<Prefs>) => { if (!prefs) return; const next = { ...prefs, ...p }; act(async () => { await app("prefs_set", { prefs: next }); set(next); document.documentElement.dataset.theme = next.theme; }); } };
}
export function ServerPage() {
  const { running, status, busy, act } = useHost();
  const { prefs, change } = usePrefs();
  return <Page title="Server" note={status ? `Running for ${clock(status.uptime)} on port ${status.port}` : "Not running"}>
    <Panel title="Power"><div className="flex flex-wrap gap-2"><button className="btn main" disabled={running || busy} onClick={() => act(() => app("server_start"), "Server started")}><Play size={14} />Start</button><button className="btn stop" disabled={!running || busy} onClick={() => act(() => app("server_stop"), "Server stopped")}><Square size={14} />Stop</button><button className="btn" disabled={!running || busy} onClick={() => act(async () => { await app("server_stop"); await app("server_start"); }, "Server restarted")}><RotateCw size={14} />Restart</button></div>
      <p className="mt-3 text-[13px] text-mist">Stopping ends any match and tells every phone. If the server crashes, it is restarted up to three times.</p></Panel>
    {prefs && <Panel title="This app"><div className="divide-y divide-white/8">
      <Toggle label="Start the server when this app opens" value={prefs.auto_start} onChange={v => change({ auto_start: v })} /><Toggle label="Open at Windows sign-in" value={prefs.launch_at_login} onChange={v => change({ launch_at_login: v })} />
      <Toggle label="Keep running in the tray when closed" hint="Quit from the tray icon." value={prefs.close_to_tray} onChange={v => change({ close_to_tray: v })} /><Toggle label="Calmer background" value={prefs.theme === "calm"} onChange={v => change({ theme: v ? "calm" : "aurora" })} /></div></Panel>}
  </Page>;
}

export function Configuration() {
  const { config, running, act, reload } = useHost();
  const [c, set] = useState<Config | null>(config);
  const [profiles, setProfiles] = useState<string[]>([]);
  const [name, setName] = useState("");
  const list = () => app<string[]>("profiles").then(setProfiles);
  useEffect(() => { set(config); }, [config]);
  useEffect(() => { list(); }, []);
  if (!c) return <Page title="Configuration"><Panel><Empty>The configuration could not be read. See the message below.</Empty></Panel></Page>;
  return <Page title="Configuration" note={running ? "Saved changes take effect the next time the server starts." : "Used the next time the server starts."} side={<button className="btn main" onClick={() => act(async () => { await app("config_set", { config: c }); await reload(); }, "Configuration saved")}>Save</button>}>
    <Panel title="Server"><div className="grid grid-cols-3 gap-4"><Field label="Server name"><input maxLength={32} value={c.name} onChange={e => set({ ...c, name: e.target.value })} /></Field><Field label="Game port"><input type="number" min={1024} max={65535} value={c.port} onChange={e => set({ ...c, port: Number(e.target.value) })} /></Field><Field label="Discovery port" hint="0 turns discovery off"><input type="number" min={0} max={65535} value={c.discovery_port} onChange={e => set({ ...c, discovery_port: Number(e.target.value) })} /></Field></div></Panel>
    <Panel title="Main room"><SettingsForm value={c.room} onChange={room => set({ ...c, room })} /></Panel>
    <Panel title="Profiles"><div className="flex gap-2"><input className="max-w-64" placeholder="Friday night" maxLength={32} value={name} onChange={e => setName(e.target.value)} /><button className="btn" disabled={!name.trim()} onClick={() => act(async () => { await app("profile_save", { name: name.trim(), config: c }); setName(""); await list(); }, "Profile saved")}>Save as profile</button></div>
      {profiles.length > 0 && <div className="mt-4 divide-y divide-white/8">{profiles.map(p => <div key={p} className="flex items-center justify-between py-2"><b>{p}</b><span className="flex gap-2"><button className="btn" onClick={() => act(async () => { await app("profile_load", { name: p }); await reload(); }, `${p} loaded`)}>Load</button><button className="btn stop" aria-label={`Delete ${p}`} onClick={() => act(async () => { await app("profile_delete", { name: p }); await list(); })}><Trash2 size={15} /></button></span></div>)}</div>}</Panel>
    <Panel title="Backup"><div className="flex gap-2"><button className="btn" onClick={() => act(async () => { await app("backup"); }, "Backup saved to your Documents folder")}>Back up settings and history</button><button className="btn" disabled={running} onClick={() => act(async () => { await app("restore"); await reload(); }, "Latest backup restored")}>Restore latest backup</button></div><p className="mt-3 text-[13px] text-mist">Stop the server before restoring. Your current data is kept beside it as a safety copy.</p></Panel>
  </Page>;
}

export function NetworkPage() {
  const { status, config, act, reload } = useHost();
  const [fw, setFw] = useState<boolean | null>(null);
  const check = () => app<boolean>("firewall_status").then(setFw).catch(() => setFw(null));
  useEffect(() => { check(); }, []);
  const net = (p: Partial<Config>) => config && act(async () => { await app("config_set", { config: { ...config, ...p } }); await reload(); }, "Saved. Restart the server to apply.");
  return <Page title="Network">
    <Panel title="Addresses">{status ? <div className="divide-y divide-white/8">{status.addresses.map(a => <CopyRow key={a} label="On your network" value={`${a}:${status.port}`} />)}<div className="flex justify-between py-2"><span className="text-mist">Automatic discovery</span><b>{status.discovery ? "Answering phones" : "Off"}</b></div></div> : <Empty>Start the server to see its addresses.</Empty>}</Panel>
    <Panel title="Windows Firewall"><p className="max-w-[62ch] text-mist">Windows blocks phones from reaching new programs until you allow them. This adds one rule for the LIGHTFORGE server, on private networks only. Windows will ask for administrator approval.</p>
      <div className="mt-4 flex items-center gap-3">{fw ? <span className="flex items-center gap-2 font-semibold text-leaf"><ShieldCheck size={17} />Allowed on private networks</span> : <button className="btn main" onClick={() => act(async () => { await app("firewall_allow"); await check(); })}>Allow through firewall</button>}<button className="btn" onClick={check}>Check again</button></div></Panel>
    {config && <Panel title="Who can connect"><div className="divide-y divide-white/8"><Toggle label="Accept players from this network" hint="Off means this computer only." value={config.lan} onChange={v => net({ lan: v })} />
      <Toggle label="Join without a code on this network" hint="Phones on your Wi-Fi just tap your server. Turn this off on shared or public Wi-Fi." value={config.open_lan} onChange={v => net({ open_lan: v })} />
      <Toggle label="Accept players from the internet" hint="Leave this off for home play. Traffic is not encrypted, and you must forward the port on your router and widen the firewall rule yourself. LIGHTFORGE never changes your router." value={config.allow_public} onChange={v => net({ allow_public: v })} /></div></Panel>}
  </Page>;
}

export function Console() {
  const { lines, act } = useHost();
  const [level, setLevel] = useState("all");
  const [find, setFind] = useState("");
  const box = useRef<HTMLDivElement>(null);
  const stick = useRef(true);
  const shown = useMemo(() => lines.filter(l => (level === "all" || l.level === level || l.kind === level) && `${l.kind} ${l.text}`.toLowerCase().includes(find.toLowerCase())), [lines, level, find]);
  const text = () => shown.map(l => `${new Date(l.time).toISOString()} ${l.level.toUpperCase()} ${l.kind}: ${l.text}`).join("\n");
  useEffect(() => { if (stick.current && box.current) box.current.scrollTop = box.current.scrollHeight; }, [shown]);
  return <Page title="Console" side={<div className="flex gap-2"><select className="w-40!" aria-label="Filter" value={level} onChange={e => setLevel(e.target.value)}>{["all", "warn", "error", "player", "match", "network", "server", "room"].map(x => <option key={x} value={x}>{x === "warn" ? "Warnings" : x === "error" ? "Errors" : label(x)}</option>)}</select><input className="w-44!" placeholder="Search" value={find} onChange={e => setFind(e.target.value)} />
    <button className="btn" onClick={() => act(() => navigator.clipboard.writeText(text()), "Copied")}>Copy</button><button className="btn" onClick={() => act(() => app("export_log", { text: text() }), "Saved to your Documents folder")}>Export</button></div>}>
    <Panel><div ref={box} onScroll={e => { const t = e.currentTarget; stick.current = t.scrollHeight - t.scrollTop - t.clientHeight < 30; }} className="text h-[calc(100vh-190px)] overflow-y-auto font-mono text-[13px] leading-6">
      {shown.length ? shown.map(l => <div key={l.seq} className="flex gap-4"><span className="shrink-0 text-mist">{new Date(l.time).toLocaleTimeString([], { hour12: false })}</span><span className="w-24 shrink-0 text-iris">{l.kind}</span><span className={l.level === "info" ? "" : "text-ember"}>{l.text}</span></div>) : <Empty>{lines.length ? "Nothing matches that filter." : "Server messages appear here."}</Empty>}</div></Panel>
  </Page>;
}

export function Updates() {
  const { act } = useHost();
  const [r, set] = useState<{ current: string; latest: string | null; url: string } | null>(null);
  return <Page title="Updates" note="Checking contacts GitHub. LIGHTFORGE never checks on its own.">
    <Panel><button className="btn main" onClick={() => act(async () => set(await app("check_updates")))}>Check for updates</button>
      {r && <p className="text mt-4">{!r.latest ? "No release has been published yet." : r.latest === r.current ? `You have the latest version, ${r.current}.` : `Version ${r.latest} is available and you have ${r.current}. Download it from ${r.url}`}</p>}</Panel></Page>;
}
export function About() {
  const { act } = useHost();
  return <Page title="LIGHTFORGE" note="Your world. Your arena. Your rules.">
    <Panel><p className="max-w-[62ch]">A free, open-source AR arena game you host yourself, under the MIT licence. No accounts, no cloud and no telemetry.</p><div className="mt-3"><CopyRow label="Source code" value="https://github.com/APZXCORE/LightForge" /></div></Panel>
    <Panel title="Diagnostics"><p className="mb-4 text-mist">Copies versions and settings for a bug report. Codes, keys, addresses and folder names are left out.</p><button className="btn" onClick={() => act(async () => navigator.clipboard.writeText(await app<string>("diagnostics")), "Copied")}>Copy diagnostics</button></Panel></Page>;
}
