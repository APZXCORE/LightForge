import { Check, Copy } from "lucide-react";
import { createContext, type ReactNode, useContext, useState } from "react";
import type { Config, Line, Status } from "./api";

export type Ctx = { running: boolean; busy: boolean; status: Status | null; lines: Line[]; config: Config | null; crashed: string | null; act: (f: () => Promise<unknown>, done?: string) => Promise<boolean>; reload: () => Promise<void>; go: (page: string) => void };
export const Host = createContext<Ctx>(null!);
export const useHost = () => useContext(Host);

export const Panel = ({ title, side, children, className = "" }: { title?: string; side?: ReactNode; children: ReactNode; className?: string }) => (
  <section className={`glass p-5 ${className}`}>
    {title && <header className="mb-4 flex min-h-6 items-center justify-between gap-3"><h2>{title}</h2>{side}</header>}
    {children}
  </section>
);
export const Page = ({ title, note, side, children }: { title: string; note?: string; side?: ReactNode; children: ReactNode }) => (
  <div className="page flex flex-col gap-4">
    <header className="flex flex-wrap items-end justify-between gap-3"><div><h1>{title}</h1>{note && <p className="mt-1 max-w-[62ch] text-mist">{note}</p>}</div>{side}</header>
    {children}
  </div>
);
export const Empty = ({ children }: { children: ReactNode }) => <p className="inset px-4 py-8 text-center text-mist">{children}</p>;
export const Field = ({ label, hint, children }: { label: string; hint?: string; children: ReactNode }) => (
  <label className="block"><span className="mb-1.5 block font-medium">{label}</span>{children}{hint && <span className="mt-1.5 block text-[13px] text-mist">{hint}</span>}</label>
);
export const Toggle = ({ label, hint, value, onChange, disabled }: { label: string; hint?: string; value: boolean; onChange: (v: boolean) => void; disabled?: boolean }) => (
  <label className="flex items-center justify-between gap-6 py-2.5"><span><span className="font-medium">{label}</span>{hint && <span className="block text-[13px] text-mist">{hint}</span>}</span>
    <input type="checkbox" checked={value} disabled={disabled} onChange={e => onChange(e.target.checked)} /></label>
);
export const CopyRow = ({ label, value }: { label: string; value: string }) => {
  const [ok, set] = useState(false);
  const copy = async () => { await navigator.clipboard.writeText(value); set(true); setTimeout(() => set(false), 1400); };
  return <div className="flex items-center justify-between gap-3 py-2"><span className="text-mist">{label}</span>
    <button className="flex min-h-8 min-w-0 items-center gap-2 rounded-lg px-2 font-semibold hover:bg-white/10" onClick={copy} aria-label={`Copy ${label}`}><span className="truncate">{value}</span>{ok ? <Check size={15} className="shrink-0 text-leaf" /> : <Copy size={15} className="shrink-0 text-mist" />}</button></div>;
};
/** Live trace of real samples only; it starts empty and fills as readings arrive. */
export const Trace = ({ data, max }: { data: number[]; max: number }) => (
  <svg viewBox="0 0 59 20" preserveAspectRatio="none" className="mt-3 h-9 w-full" aria-hidden>
    <polyline fill="none" stroke="var(--color-ion)" strokeWidth="1.5" vectorEffect="non-scaling-stroke" points={data.map((v, i) => `${60 - data.length + i},${19 - Math.min(1, v / max) * 18}`).join(" ")} />
  </svg>
);
