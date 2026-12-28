import { invoke } from "@tauri-apps/api/core";

export const MODES = ["free_for_all", "team_deathmatch", "core_rush", "king_of_the_arena", "survival", "infection", "reactor_defense", "battle_royale"] as const;
export const MAPS = ["neon_city", "quantum_reactor", "void_station", "cyber_underground", "alien_frontier", "energy_laboratory"] as const;
export const SKILLS = ["easy", "normal", "hard", "extreme"] as const;
export type Settings = { mode: string; map: string; bots: number; difficulty: string; max_players: number; time_limit: number; score_limit: number };
export type Player = { id: number; name: string; team: number; ready: boolean; connected: boolean; calibrated: boolean; ping_ms: number; joined: number; kills: number | null; deaths: number | null; assists: number | null; score: number | null };
export type Room = { id: string; code: string; settings: Settings; in_match: boolean; match_seconds: number | null; players: Player[] };
export type Status = { version: string; protocol: number; name: string; port: number; lan: boolean; allow_public: boolean; discovery: boolean; addresses: string[]; uptime: number; cpu: number; ram: number; rooms: Room[] };
export type Line = { seq: number; time: number; level: "info" | "warn" | "error"; kind: string; text: string };
export type Config = { name: string; port: number; discovery_port: number; lan: boolean; allow_public: boolean; open_lan: boolean; room: Settings };
export type Prefs = { auto_start: boolean; launch_at_login: boolean; close_to_tray: boolean; theme: string };
export type Match = { ended: number; room: string; mode: string; map: string; winner: string; seconds: number; standings: { name: string; bot: boolean; score: number; kills: number; deaths: number }[] };
export type Veteran = { name: string; matches: number; wins: number; kills: number; deaths: number; assists: number; last_seen: number };

export const server = <T = unknown>(method: string, path: string, body: unknown = {}) => invoke<T>("server_api", { method, path, body });
export const app = <T = void>(cmd: string, args: Record<string, unknown> = {}) => invoke<T>(cmd, args);

const names: Record<string, string> = { king_of_the_arena: "King of the Arena" };
export const label = (s: string) => names[s] ?? s.split("_").map(w => w[0].toUpperCase() + w.slice(1)).join(" ");
export const clock = (s: number) => { const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return (h ? `${h}:${String(m).padStart(2, "0")}` : `${m}`) + `:${String(Math.floor(s) % 60).padStart(2, "0")}`; };
export const when = (ms: number) => new Date(ms).toLocaleString([], { dateStyle: "medium", timeStyle: "short" });
