# MAMS Modern: source code

Source for the redesigned MAMS staff attendance app (KSoft), black and gold theme, works on phone and desktop.

**Stack:** React 19 + TypeScript, TanStack Start / TanStack Router (file-based routes in `src/routes`), Tailwind CSS v4 (theme lives in `src/styles.css`, no tailwind.config), shadcn/ui, lucide-react icons, sonner toasts.

**Fonts:** load from Google Fonts in the page head: Manrope (400, 500, 600, 700) and Space Grotesk (500, 600, 700):

```html
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Manrope:wght@400;500;600;700&family=Space+Grotesk:wght@500;600;700&display=swap">
```

**Not included:** `src/components/ui/*` are unmodified shadcn/ui components (Input, Label, Textarea are the ones used). Install them with `npx shadcn@latest add input label textarea sonner`. The logo image `src/assets/mams-logo.png` is the KSoft circuit "M" logo from the original repo (`assets/images/logo.png`). The root layout should render `<Toaster position="top-center" />` from sonner.

**Status:** all data is sample data in `mock-data.ts`, sign-in accepts anything, and the face scan is an animation only (no camera or recognition yet).

## Files

- `src/styles.css`
- `src/components/mams/app-shell.tsx`
- `src/components/mams/bits.tsx`
- `src/routes/index.tsx`
- `src/routes/staff.index.tsx`
- `src/routes/staff.leave.tsx`
- `src/routes/staff.profile.tsx`
- `src/routes/admin.index.tsx`
- `src/routes/admin.leave.tsx`
- `src/lib/working-hours.ts`
- `src/lib/mock-data.ts`
- `src/lib/head.ts`
- `src/lib/utils.ts`

## `src/styles.css`

```css
/*
 * Tailwind v4 entry: config lives here, with no tailwind.config.js or PostCSS plugin.
 * - Keep every @import in this top block, above @theme and the rest of the file. Install an
 *   npm package before @importing its CSS. Never @import a remote URL (web fonts, CDN CSS): the
 *   build resolves @import from the filesystem. Load those with a <link> in the head() of
 *   src/routes/__root.tsx and name the family in a --font-* token in @theme inline below.
 */
@import "tailwindcss" source(none);
@source "../src";
@import "tw-animate-css";

@custom-variant dark (&:is(.dark *));

/*
 * Design system definition.
 *
 * The design lives in this file: oklch color tokens on the shadcn variables
 * (--background, --foreground, --primary, --secondary, --muted, --accent, ...) plus
 * new tokens as needed, font tokens, and custom styles and animations.
 *
 * The @theme inline block maps CSS custom properties to Tailwind utility
 * classes (e.g. --color-primary -> bg-primary, text-primary).
 *
 * The :root and .dark blocks define the actual color values using oklch.
 * All colors MUST use oklch format.
 *
 * To add a new semantic color:
 * 1. Add the variable to :root (light value) and .dark (dark value)
 * 2. Register it in @theme inline as --color-<name>: var(--<name>)
 */

@theme inline {
  --radius-sm: calc(var(--radius) - 4px);
  --radius-md: calc(var(--radius) - 2px);
  --radius-lg: var(--radius);
  --radius-xl: calc(var(--radius) + 4px);
  --radius-2xl: calc(var(--radius) + 8px);
  --radius-3xl: calc(var(--radius) + 12px);
  --radius-4xl: calc(var(--radius) + 16px);
  --color-background: var(--background);
  --color-foreground: var(--foreground);
  --color-card: var(--card);
  --color-card-foreground: var(--card-foreground);
  --color-popover: var(--popover);
  --color-popover-foreground: var(--popover-foreground);
  --color-primary: var(--primary);
  --color-primary-foreground: var(--primary-foreground);
  --color-secondary: var(--secondary);
  --color-secondary-foreground: var(--secondary-foreground);
  --color-muted: var(--muted);
  --color-muted-foreground: var(--muted-foreground);
  --color-accent: var(--accent);
  --color-accent-foreground: var(--accent-foreground);
  --color-destructive: var(--destructive);
  --color-destructive-foreground: var(--destructive-foreground);
  --color-border: var(--border);
  --color-input: var(--input);
  --color-ring: var(--ring);
  --color-ring-offset-background: var(--background);
  --color-chart-1: var(--chart-1);
  --color-chart-2: var(--chart-2);
  --color-chart-3: var(--chart-3);
  --color-chart-4: var(--chart-4);
  --color-chart-5: var(--chart-5);
  --color-success: var(--success);
  --color-warning: var(--warning);
  --font-sans: "Manrope", ui-sans-serif, system-ui, sans-serif;
  --font-display: "Space Grotesk", ui-sans-serif, system-ui, sans-serif;
  --color-sidebar: var(--sidebar);
  --color-sidebar-foreground: var(--sidebar-foreground);
  --color-sidebar-primary: var(--sidebar-primary);
  --color-sidebar-primary-foreground: var(--sidebar-primary-foreground);
  --color-sidebar-accent: var(--sidebar-accent);
  --color-sidebar-accent-foreground: var(--sidebar-accent-foreground);
  --color-sidebar-border: var(--sidebar-border);
  --color-sidebar-ring: var(--sidebar-ring);
}

:root {
  --radius: 0.875rem;
  --background: oklch(0.985 0.006 85);
  --foreground: oklch(0.18 0.01 70);
  --card: oklch(1 0 0);
  --card-foreground: oklch(0.18 0.01 70);
  --popover: oklch(1 0 0);
  --popover-foreground: oklch(0.18 0.01 70);
  --primary: oklch(0.72 0.14 80);
  --primary-foreground: oklch(0.17 0.01 70);
  --secondary: oklch(0.2 0.012 70);
  --secondary-foreground: oklch(0.97 0.01 85);
  --muted: oklch(0.955 0.01 85);
  --muted-foreground: oklch(0.5 0.015 70);
  --accent: oklch(0.94 0.045 88);
  --accent-foreground: oklch(0.32 0.06 75);
  --destructive: oklch(0.6 0.2 27);
  --destructive-foreground: oklch(0.98 0 0);
  --success: oklch(0.62 0.14 155);
  --warning: oklch(0.72 0.15 60);
  --border: oklch(0.91 0.012 85);
  --input: oklch(0.91 0.012 85);
  --ring: oklch(0.72 0.14 80);
  --chart-1: oklch(0.72 0.14 80);
  --chart-2: oklch(0.62 0.14 155);
  --chart-3: oklch(0.72 0.15 60);
  --chart-4: oklch(0.6 0.2 27);
  --chart-5: oklch(0.3 0.01 70);
  --sidebar: oklch(0.17 0.01 70);
  --sidebar-foreground: oklch(0.92 0.01 85);
  --sidebar-primary: oklch(0.76 0.14 82);
  --sidebar-primary-foreground: oklch(0.17 0.01 70);
  --sidebar-accent: oklch(0.24 0.012 70);
  --sidebar-accent-foreground: oklch(0.98 0.01 85);
  --sidebar-border: oklch(0.28 0.012 70);
  --sidebar-ring: oklch(0.72 0.14 80);
  --gradient-gold: linear-gradient(135deg, oklch(0.8 0.13 88), oklch(0.66 0.14 72));
  --gradient-ink: radial-gradient(120% 120% at 0% 0%, oklch(0.27 0.02 75), oklch(0.15 0.01 70) 60%);
  --shadow-gold: 0 14px 40px -14px color-mix(in oklab, var(--primary) 60%, transparent);
  --shadow-soft: 0 1px 2px color-mix(in oklab, var(--foreground) 6%, transparent), 0 8px 24px -12px color-mix(in oklab, var(--foreground) 14%, transparent);
}

@layer base {
  * {
    border-color: var(--color-border);
  }

  body {
    background-color: var(--color-background);
    color: var(--color-foreground);
  }
}

@utility bg-gold { background-image: var(--gradient-gold); }
@utility bg-ink { background-image: var(--gradient-ink); }
@utility shadow-gold { box-shadow: var(--shadow-gold); }
@utility shadow-soft { box-shadow: var(--shadow-soft); }
@utility circuit-grid {
  background-image: linear-gradient(color-mix(in oklab, var(--primary) 12%, transparent) 1px, transparent 1px),
    linear-gradient(90deg, color-mix(in oklab, var(--primary) 12%, transparent) 1px, transparent 1px);
  background-size: 32px 32px;
}
@keyframes scan { 0%,100% { top: 8%; } 50% { top: 88%; } }
@utility animate-scan { animation: scan 2.4s ease-in-out infinite; }
```

## `src/components/mams/app-shell.tsx`

```tsx
import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { Bell, CalendarDays, ClipboardCheck, Fingerprint, LayoutDashboard, LogOut, UserRound } from "lucide-react";
import { Logo, Initials } from "./bits";

type NavItem = { to: "/staff" | "/staff/leave" | "/staff/profile" | "/admin" | "/admin/leave"; label: string; icon: typeof Bell };

const NAV: Record<"staff" | "admin", NavItem[]> = {
  staff: [
    { to: "/staff", label: "Clock in", icon: Fingerprint },
    { to: "/staff/leave", label: "Leave", icon: CalendarDays },
    { to: "/staff/profile", label: "Profile", icon: UserRound },
  ],
  admin: [
    { to: "/admin", label: "Overview", icon: LayoutDashboard },
    { to: "/admin/leave", label: "Approvals", icon: ClipboardCheck },
  ],
};

export function AppShell({ role, user, title, subtitle, children }: { role: "staff" | "admin"; user: string; title: string; subtitle?: string; children: ReactNode }) {
  const items = NAV[role];
  return (
    <div className="min-h-screen bg-background lg:grid lg:grid-cols-[260px_minmax(0,1fr)]">
      <aside className="sticky top-0 hidden h-screen flex-col bg-sidebar p-5 text-sidebar-foreground lg:flex">
        <div className="flex items-center gap-3">
          <Logo />
          <div>
            <div className="font-display text-lg font-bold tracking-wide text-sidebar-accent-foreground">MAMS</div>
            <div className="text-[11px] uppercase tracking-[0.2em] text-sidebar-primary">{role === "admin" ? "Admin console" : "Staff portal"}</div>
          </div>
        </div>
        <nav className="mt-10 flex flex-col gap-1">
          {items.map((it) => (
            <Link
              key={it.to}
              to={it.to}
              activeOptions={{ exact: true }}
              className="flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition-colors hover:bg-sidebar-accent data-[status=active]:bg-sidebar-primary data-[status=active]:text-sidebar-primary-foreground"
            >
              <it.icon className="size-4" />
              {it.label}
            </Link>
          ))}
        </nav>
        <div className="mt-auto rounded-2xl border border-sidebar-border bg-sidebar-accent p-3">
          <div className="flex items-center gap-3">
            <Initials name={user} />
            <div className="min-w-0">
              <div className="truncate text-sm font-semibold text-sidebar-accent-foreground">{user}</div>
              <div className="text-xs capitalize opacity-70">{role}</div>
            </div>
            <Link to="/" aria-label="Sign out" className="ml-auto rounded-lg p-2 hover:bg-sidebar">
              <LogOut className="size-4" />
            </Link>
          </div>
        </div>
      </aside>

      <div className="min-w-0 pb-24 lg:pb-0">
        <header className="sticky top-0 z-20 border-b bg-background/85 backdrop-blur-md">
          <div className="mx-auto grid max-w-6xl grid-cols-[minmax(0,1fr)_auto] items-center gap-3 px-4 py-4 sm:px-8">
            <div className="flex min-w-0 items-center gap-3">
              <Logo className="size-9 lg:hidden" />
              <div className="min-w-0">
                <h1 className="truncate font-display text-xl font-bold sm:text-2xl">{title}</h1>
                {subtitle && <p className="truncate text-sm text-muted-foreground">{subtitle}</p>}
              </div>
            </div>
            <div className="flex items-center gap-2">
              <button aria-label="Notifications" className="relative grid size-10 place-items-center rounded-xl border bg-card hover:bg-muted">
                <Bell className="size-4" />
                <span className="absolute right-2 top-2 size-2 rounded-full bg-primary" />
              </button>
              <Link to="/" aria-label="Sign out" className="grid size-10 place-items-center rounded-xl border bg-card hover:bg-muted lg:hidden">
                <LogOut className="size-4" />
              </Link>
            </div>
          </div>
        </header>
        <main className="mx-auto max-w-6xl px-4 py-6 sm:px-8 sm:py-8">{children}</main>
      </div>

      <nav className="fixed inset-x-3 bottom-3 z-30 flex justify-around rounded-2xl bg-sidebar p-1.5 text-sidebar-foreground shadow-gold lg:hidden">
        {items.map((it) => (
          <Link
            key={it.to}
            to={it.to}
            activeOptions={{ exact: true }}
            className="flex flex-1 flex-col items-center gap-1 rounded-xl py-2 text-[11px] font-medium data-[status=active]:bg-sidebar-primary data-[status=active]:text-sidebar-primary-foreground"
          >
            <it.icon className="size-5" />
            {it.label}
          </Link>
        ))}
      </nav>
    </div>
  );
}
```

## `src/components/mams/bits.tsx`

```tsx
import type { ReactNode } from "react";
import logo from "@/assets/mams-logo.png";
import { cn } from "@/lib/utils";

export function Logo({ className }: { className?: string }) {
  return <img src={logo} alt="MAMS" width={40} height={40} className={cn("size-10 rounded-xl", className)} />;
}

const tone: Record<string, string> = {
  Present: "bg-success/12 text-success ring-success/25",
  Approved: "bg-success/12 text-success ring-success/25",
  Late: "bg-warning/15 text-accent-foreground ring-warning/30",
  Pending: "bg-accent text-accent-foreground ring-primary/30",
  Leave: "bg-muted text-muted-foreground ring-border",
  Absent: "bg-destructive/10 text-destructive ring-destructive/25",
  Rejected: "bg-destructive/10 text-destructive ring-destructive/25",
};

export function StatusPill({ status }: { status: string }) {
  return (
    <span className={cn("inline-flex shrink-0 items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold ring-1", tone[status] ?? tone["Leave"])}>
      <span className="size-1.5 rounded-full bg-current" />
      {status}
    </span>
  );
}

export function Panel({ title, action, children, className }: { title?: string; action?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <section className={cn("rounded-2xl border bg-card p-5 shadow-soft", className)}>
      {title && (
        <div className="mb-4 flex items-center justify-between gap-3">
          <h2 className="font-display text-base font-semibold">{title}</h2>
          {action}
        </div>
      )}
      {children}
    </section>
  );
}

export function Stat({ label, value, hint, icon }: { label: string; value: string; hint?: string; icon: ReactNode }) {
  return (
    <div className="rounded-2xl border bg-card p-4 shadow-soft">
      <div className="flex items-center justify-between">
        <span className="text-xs font-medium uppercase tracking-wider text-muted-foreground">{label}</span>
        <span className="grid size-8 place-items-center rounded-lg bg-accent text-accent-foreground">{icon}</span>
      </div>
      <div className="mt-3 font-display text-2xl font-bold">{value}</div>
      {hint && <div className="mt-0.5 text-xs text-muted-foreground">{hint}</div>}
    </div>
  );
}

export function Initials({ name, className }: { name: string; className?: string }) {
  const i = name.split(" ").map((p) => p[0]).slice(0, 2).join("");
  return <span className={cn("grid size-9 shrink-0 place-items-center rounded-full bg-secondary font-display text-xs font-semibold text-primary", className)}>{i}</span>;
}
```

## `src/routes/index.tsx`

```tsx
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useState } from "react";
import { ScanFace, ShieldCheck, Timer, ArrowRight } from "lucide-react";
import { Logo } from "@/components/mams/bits";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { pageHead } from "@/lib/head";
import { cn } from "@/lib/utils";

export const Route = createFileRoute("/")({
  head: () => pageHead("Sign in", "Sign in to MAMS, KSoft's face-recognition staff attendance system."),
  component: Login,
});

function Login() {
  const [role, setRole] = useState<"staff" | "admin">("staff");
  const navigate = useNavigate();
  return (
    <div className="grid min-h-screen lg:grid-cols-[1.1fr_1fr]">
      <div className="relative hidden overflow-hidden bg-ink p-12 text-sidebar-foreground lg:flex lg:flex-col">
        <div className="circuit-grid absolute inset-0 opacity-40" />
        <div className="relative flex items-center gap-3">
          <Logo />
          <span className="font-display text-xl font-bold tracking-wide text-sidebar-accent-foreground">MAMS</span>
        </div>
        <div className="relative mt-auto max-w-lg">
          <p className="text-xs font-semibold uppercase tracking-[0.3em] text-sidebar-primary">KSoft Attendance</p>
          <h2 className="mt-4 font-display text-5xl font-bold leading-[1.05] text-sidebar-accent-foreground">
            Your face is your <span className="bg-gold bg-clip-text text-transparent">time card.</span>
          </h2>
          <p className="mt-5 text-base opacity-75">Check in in seconds with face recognition, see lateness at a glance and handle leave without the paperwork.</p>
          <div className="mt-10 grid grid-cols-3 gap-3">
            {[
              { icon: ScanFace, t: "Face check-in" },
              { icon: Timer, t: "Late detection" },
              { icon: ShieldCheck, t: "Location verified" },
            ].map((f) => (
              <div key={f.t} className="rounded-2xl border border-sidebar-border bg-sidebar-accent/60 p-4">
                <f.icon className="size-5 text-sidebar-primary" />
                <div className="mt-3 text-sm font-medium text-sidebar-accent-foreground">{f.t}</div>
              </div>
            ))}
          </div>
        </div>
      </div>

      <div className="flex flex-col justify-center px-6 py-12 sm:px-12">
        <div className="mx-auto w-full max-w-sm">
          <div className="mb-8 flex items-center gap-3 lg:hidden">
            <Logo />
            <span className="font-display text-xl font-bold">MAMS</span>
          </div>
          <h1 className="font-display text-3xl font-bold">Welcome back</h1>
          <p className="mt-2 text-sm text-muted-foreground">Sign in with your KSoft staff ID.</p>

          <div className="mt-8 grid grid-cols-2 rounded-xl bg-muted p-1" role="tablist">
            {(["staff", "admin"] as const).map((r) => (
              <button
                key={r}
                role="tab"
                aria-selected={role === r}
                onClick={() => setRole(r)}
                className={cn("rounded-lg py-2 text-sm font-semibold capitalize transition-all", role === r ? "bg-card shadow-soft" : "text-muted-foreground")}
              >
                {r}
              </button>
            ))}
          </div>

          <form
            className="mt-6 space-y-4"
            onSubmit={(e) => {
              e.preventDefault();
              navigate({ to: role === "admin" ? "/admin" : "/staff" });
            }}
          >
            <div className="space-y-2">
              <Label htmlFor="sid">Staff ID</Label>
              <Input id="sid" defaultValue={role === "admin" ? "KS-ADMIN" : "KS-0142"} className="h-11" />
            </div>
            <div className="space-y-2">
              <Label htmlFor="pw">Password</Label>
              <Input id="pw" type="password" defaultValue="demo1234" className="h-11" />
            </div>
            <button type="submit" className="group flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-gold font-semibold text-primary-foreground shadow-gold transition-transform hover:-translate-y-0.5">
              Sign in as {role}
              <ArrowRight className="size-4 transition-transform group-hover:translate-x-0.5" />
            </button>
          </form>
          <p className="mt-6 text-center text-xs text-muted-foreground">Preview mode — any details will sign you in.</p>
        </div>
      </div>
    </div>
  );
}
```

## `src/routes/staff.index.tsx`

```tsx
import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useRef, useState } from "react";
import { CalendarCheck, Clock, MapPin, ScanFace, TimerReset, X } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/mams/app-shell";
import { Panel, Stat, StatusPill } from "@/components/mams/bits";
import { currentStaff, myAttendance, notifications } from "@/lib/mock-data";
import { checkInStatus, formatHours, WORKING_HOURS } from "@/lib/working-hours";
import { pageHead } from "@/lib/head";

export const Route = createFileRoute("/staff/")({
  head: () => pageHead("Clock in", "Check in with face recognition and review your attendance."),
  component: StaffHome,
});

function useNow() {
  const [now, setNow] = useState<Date | null>(null);
  useEffect(() => {
    setNow(new Date());
    const id = setInterval(() => setNow(new Date()), 1000);
    return () => clearInterval(id);
  }, []);
  return now;
}

function StaffHome() {
  const now = useNow();
  const [scanning, setScanning] = useState(false);
  const [checkedIn, setCheckedIn] = useState<{ time: string; status: string } | null>(null);
  const today = now ? WORKING_HOURS[now.getDay()] ?? null : null;

  function finishScan() {
    const t = new Date();
    const status = checkInStatus(t);
    setScanning(false);
    setCheckedIn({ time: t.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }), status });
    toast.success(status === "Late" ? "Checked in — marked Late" : "Checked in successfully");
  }

  return (
    <AppShell role="staff" user={currentStaff.name} title={`Hi, ${currentStaff.name.split(" ")[0]}`} subtitle={now?.toLocaleDateString([], { weekday: "long", day: "numeric", month: "long" }) ?? " "}>
      <div className="grid gap-6 lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)]">
        <section className="relative overflow-hidden rounded-3xl bg-ink p-6 text-sidebar-foreground shadow-gold sm:p-8">
          <div className="circuit-grid absolute inset-0 opacity-30" />
          <div className="relative">
            <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-[0.25em] text-sidebar-primary">
              <span className="size-2 animate-pulse rounded-full bg-sidebar-primary" /> Live
            </div>
            <div className="mt-4 font-display text-5xl font-bold tabular-nums text-sidebar-accent-foreground sm:text-6xl">
              {now ? now.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" }) : "--:--:--"}
            </div>
            <div className="mt-2 flex flex-wrap items-center gap-x-4 gap-y-1 text-sm opacity-75">
              <span className="flex items-center gap-1.5"><Clock className="size-4" /> Today: {formatHours(today)}</span>
              <span className="flex items-center gap-1.5"><MapPin className="size-4" /> KSoft HQ · in range</span>
            </div>

            {checkedIn ? (
              <div className="mt-8 flex flex-wrap items-center gap-4 rounded-2xl border border-sidebar-border bg-sidebar-accent/70 p-4">
                <div>
                  <div className="text-xs opacity-70">Checked in at</div>
                  <div className="font-display text-2xl font-bold text-sidebar-accent-foreground">{checkedIn.time}</div>
                </div>
                <StatusPill status={checkedIn.status} />
                <button onClick={() => { setCheckedIn(null); toast("Checked out. See you tomorrow!"); }} className="ml-auto rounded-xl border border-sidebar-border px-4 py-2 text-sm font-semibold hover:bg-sidebar">
                  Check out
                </button>
              </div>
            ) : (
              <button onClick={() => setScanning(true)} className="mt-8 flex w-full items-center justify-center gap-3 rounded-2xl bg-gold px-6 py-4 font-display text-lg font-semibold text-primary-foreground transition-transform hover:-translate-y-0.5 sm:w-auto">
                <ScanFace className="size-6" /> Check in with face
              </button>
            )}
          </div>
        </section>

        <div className="grid grid-cols-2 gap-4">
          <Stat label="This month" value="18 / 20" hint="days present" icon={<CalendarCheck className="size-4" />} />
          <Stat label="Late" value="2" hint="this month" icon={<TimerReset className="size-4" />} />
          <Panel title="Notifications" className="col-span-2">
            <ul className="space-y-3">
              {notifications.map((n) => (
                <li key={n.id} className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-start gap-3">
                  <span className="mt-1.5 size-2 rounded-full bg-primary" />
                  <div className="min-w-0">
                    <div className="text-sm font-semibold">{n.title}</div>
                    <div className="text-xs text-muted-foreground">{n.body}</div>
                  </div>
                  <span className="text-xs text-muted-foreground">{n.time}</span>
                </li>
              ))}
            </ul>
          </Panel>
        </div>
      </div>

      <Panel title="Recent attendance" className="mt-6">
        <div className="divide-y">
          {myAttendance.map((a) => (
            <div key={a.date} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-3 py-3 sm:grid-cols-[1.2fr_1fr_1fr_auto]">
              <div className="font-medium">{a.date}</div>
              <div className="hidden text-sm text-muted-foreground sm:block">In · {a.checkIn}</div>
              <div className="hidden text-sm text-muted-foreground sm:block">Out · {a.checkOut ?? "—"}</div>
              <StatusPill status={a.status} />
            </div>
          ))}
        </div>
      </Panel>

      {scanning && <FaceScan onDone={finishScan} onCancel={() => setScanning(false)} />}
    </AppShell>
  );
}

function FaceScan({ onDone, onCancel }: { onDone: () => void; onCancel: () => void }) {
  const done = useRef(onDone);
  done.current = onDone;
  useEffect(() => {
    const id = setTimeout(() => done.current(), 2600);
    return () => clearTimeout(id);
  }, []);
  return (
    <div role="dialog" aria-label="Face scan" className="fixed inset-0 z-50 grid place-items-center bg-sidebar/80 p-4 backdrop-blur-sm">
      <div className="w-full max-w-sm rounded-3xl bg-ink p-6 text-center text-sidebar-foreground shadow-gold">
        <div className="flex justify-end">
          <button aria-label="Cancel scan" onClick={onCancel} className="rounded-lg p-1.5 hover:bg-sidebar-accent"><X className="size-4" /></button>
        </div>
        <div className="relative mx-auto mt-2 aspect-square w-56 overflow-hidden rounded-[2rem] border-2 border-sidebar-primary/60 bg-sidebar">
          <ScanFace className="absolute inset-0 m-auto size-28 text-sidebar-primary/40" />
          <div className="animate-scan absolute inset-x-4 h-0.5 rounded-full bg-sidebar-primary shadow-gold" />
          {["left-3 top-3 border-l-2 border-t-2", "right-3 top-3 border-r-2 border-t-2", "left-3 bottom-3 border-l-2 border-b-2", "right-3 bottom-3 border-r-2 border-b-2"].map((c) => (
            <span key={c} className={`absolute size-6 rounded-sm border-sidebar-primary ${c}`} />
          ))}
        </div>
        <div className="mt-6 font-display text-lg font-semibold text-sidebar-accent-foreground">Scanning your face…</div>
        <p className="mt-1 text-sm opacity-70">Hold still and look at the camera.</p>
      </div>
    </div>
  );
}
```

## `src/routes/staff.leave.tsx`

```tsx
import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import { Plus } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/mams/app-shell";
import { Panel, StatusPill } from "@/components/mams/bits";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { currentStaff, leaveBalance, myLeaves, type Leave } from "@/lib/mock-data";
import { pageHead } from "@/lib/head";
import { cn } from "@/lib/utils";

export const Route = createFileRoute("/staff/leave")({
  head: () => pageHead("Leave", "Apply for leave and track your balances and requests."),
  component: LeavePage,
});

const TYPES = ["Annual", "Medical", "Emergency"];

function LeavePage() {
  const [leaves, setLeaves] = useState<Leave[]>(myLeaves);
  const [type, setType] = useState("Annual");
  return (
    <AppShell role="staff" user={currentStaff.name} title="Leave" subtitle="Balances, requests and new applications">
      <div className="grid gap-4 sm:grid-cols-3">
        {leaveBalance.map((b) => (
          <div key={b.type} className="rounded-2xl border bg-card p-5 shadow-soft">
            <div className="flex items-baseline justify-between">
              <span className="text-sm font-medium text-muted-foreground">{b.type}</span>
              <span className="font-display text-2xl font-bold">{b.total - b.used}<span className="text-sm font-medium text-muted-foreground"> / {b.total}</span></span>
            </div>
            <div className="mt-4 h-2 overflow-hidden rounded-full bg-muted">
              <div className="h-full rounded-full bg-gold" style={{ width: `${((b.total - b.used) / b.total) * 100}%` }} />
            </div>
            <div className="mt-2 text-xs text-muted-foreground">{b.used} days used</div>
          </div>
        ))}
      </div>

      <div className="mt-6 grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.3fr)]">
        <Panel title="New application">
          <form
            className="space-y-4"
            onSubmit={(e) => {
              e.preventDefault();
              const f = new FormData(e.currentTarget);
              setLeaves((l) => [{ id: crypto.randomUUID(), name: currentStaff.name, type, from: String(f.get("from")), to: String(f.get("to")), days: 1, reason: String(f.get("reason")), status: "Pending" }, ...l]);
              e.currentTarget.reset();
              toast.success("Leave request sent to admin");
            }}
          >
            <div className="flex flex-wrap gap-2">
              {TYPES.map((t) => (
                <button type="button" key={t} onClick={() => setType(t)} className={cn("rounded-full border px-4 py-1.5 text-sm font-medium", type === t ? "border-primary bg-accent text-accent-foreground" : "text-muted-foreground")}>
                  {t}
                </button>
              ))}
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div className="space-y-2"><Label htmlFor="from">From</Label><Input id="from" name="from" type="date" required /></div>
              <div className="space-y-2"><Label htmlFor="to">To</Label><Input id="to" name="to" type="date" required /></div>
            </div>
            <div className="space-y-2"><Label htmlFor="reason">Reason</Label><Textarea id="reason" name="reason" rows={3} required placeholder="Briefly explain your leave" /></div>
            <button type="submit" className="flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-gold font-semibold text-primary-foreground shadow-gold">
              <Plus className="size-4" /> Submit request
            </button>
          </form>
        </Panel>

        <Panel title="My requests">
          <ul className="divide-y">
            {leaves.map((l) => (
              <li key={l.id} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-3 py-3">
                <div className="min-w-0">
                  <div className="font-medium">{l.type} leave · {l.from === l.to ? l.from : `${l.from} – ${l.to}`}</div>
                  <div className="truncate text-sm text-muted-foreground">{l.reason}</div>
                </div>
                <StatusPill status={l.status} />
              </li>
            ))}
          </ul>
        </Panel>
      </div>
    </AppShell>
  );
}
```

## `src/routes/staff.profile.tsx`

```tsx
import { createFileRoute } from "@tanstack/react-router";
import { AppShell } from "@/components/mams/app-shell";
import { Initials, Panel } from "@/components/mams/bits";
import { currentStaff } from "@/lib/mock-data";
import { DAY_NAMES, WORKING_HOURS, formatHours } from "@/lib/working-hours";
import { pageHead } from "@/lib/head";

export const Route = createFileRoute("/staff/profile")({
  head: () => pageHead("Profile", "Your staff details and working hours."),
  component: Profile,
});

function Profile() {
  const s = currentStaff;
  const order = [1, 2, 3, 4, 5, 6, 0];
  return (
    <AppShell role="staff" user={s.name} title="Profile">
      <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]">
        <section className="overflow-hidden rounded-3xl border bg-card shadow-soft">
          <div className="circuit-grid h-28 bg-ink" />
          <div className="-mt-10 px-6 pb-6">
            <Initials name={s.name} className="size-20 border-4 border-card text-xl" />
            <h2 className="mt-3 font-display text-2xl font-bold">{s.name}</h2>
            <p className="text-sm text-muted-foreground">{s.role} · {s.department}</p>
            <dl className="mt-6 grid grid-cols-2 gap-4 text-sm">
              {[["Staff ID", s.staffId], ["Email", s.email], ["Department", s.department], ["Joined", s.joinDate]].map(([k, v]) => (
                <div key={k} className="min-w-0">
                  <dt className="text-xs uppercase tracking-wider text-muted-foreground">{k}</dt>
                  <dd className="mt-1 truncate font-medium">{v}</dd>
                </div>
              ))}
            </dl>
          </div>
        </section>
        <Panel title="Working hours">
          <ul className="divide-y">
            {order.map((d) => (
              <li key={d} className="flex items-center justify-between py-3 text-sm">
                <span className="font-medium">{DAY_NAMES[d]}</span>
                <span className={WORKING_HOURS[d] ? "" : "text-muted-foreground"}>{formatHours(WORKING_HOURS[d] ?? null)}</span>
              </li>
            ))}
          </ul>
          <p className="mt-4 rounded-xl bg-accent p-3 text-xs text-accent-foreground">Check-ins after the start time are marked Late automatically.</p>
        </Panel>
      </div>
    </AppShell>
  );
}
```

## `src/routes/admin.index.tsx`

```tsx
import { createFileRoute } from "@tanstack/react-router";
import { CalendarOff, TimerReset, UserCheck, Users } from "lucide-react";
import { AppShell } from "@/components/mams/app-shell";
import { Initials, Panel, Stat, StatusPill } from "@/components/mams/bits";
import { teamToday, weekTrend } from "@/lib/mock-data";
import { pageHead } from "@/lib/head";

export const Route = createFileRoute("/admin/")({
  head: () => pageHead("Admin overview", "Today's attendance, lateness and weekly trends across the team."),
  component: AdminHome,
});

function AdminHome() {
  const max = Math.max(...weekTrend.map((w) => w.present + w.late));
  return (
    <AppShell role="admin" user="Hafiz Osman" title="Attendance overview" subtitle="Monday, 7 December">
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <Stat label="Staff" value="42" hint="active accounts" icon={<Users className="size-4" />} />
        <Stat label="Present" value="35" hint="83% of team" icon={<UserCheck className="size-4" />} />
        <Stat label="Late" value="4" hint="after 8:30 AM" icon={<TimerReset className="size-4" />} />
        <Stat label="On leave" value="3" hint="approved today" icon={<CalendarOff className="size-4" />} />
      </div>

      <div className="mt-6 grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)]">
        <Panel title="This week">
          <div className="flex h-48 items-end gap-3">
            {weekTrend.map((w) => (
              <div key={w.day} className="flex flex-1 flex-col items-center gap-2">
                <div className="flex w-full flex-col justify-end overflow-hidden rounded-lg" style={{ height: `${((w.present + w.late) / max) * 160}px` }}>
                  <div className="bg-warning" style={{ height: `${(w.late / (w.present + w.late)) * 100}%` }} />
                  <div className="flex-1 bg-gold" />
                </div>
                <span className="text-xs text-muted-foreground">{w.day}</span>
              </div>
            ))}
          </div>
          <div className="mt-4 flex gap-4 text-xs text-muted-foreground">
            <span className="flex items-center gap-1.5"><span className="size-2.5 rounded-sm bg-gold" /> On time</span>
            <span className="flex items-center gap-1.5"><span className="size-2.5 rounded-sm bg-warning" /> Late</span>
          </div>
        </Panel>

        <Panel title="Today's check-ins">
          <ul className="divide-y">
            {teamToday.map((t) => (
              <li key={t.name} className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-3 py-2.5">
                <Initials name={t.name} />
                <div className="min-w-0">
                  <div className="truncate text-sm font-semibold">{t.name}</div>
                  <div className="text-xs text-muted-foreground">{t.dept} · {t.checkIn}</div>
                </div>
                <StatusPill status={t.status} />
              </li>
            ))}
          </ul>
        </Panel>
      </div>
    </AppShell>
  );
}
```

## `src/routes/admin.leave.tsx`

```tsx
import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import { Check, X } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/mams/app-shell";
import { Initials, Panel, StatusPill } from "@/components/mams/bits";
import { pendingLeaves, type Leave } from "@/lib/mock-data";
import { pageHead } from "@/lib/head";

export const Route = createFileRoute("/admin/leave")({
  head: () => pageHead("Leave approvals", "Review and approve staff leave requests."),
  component: AdminLeave,
});

function AdminLeave() {
  const [items, setItems] = useState<Leave[]>(pendingLeaves);
  const decide = (id: string, status: "Approved" | "Rejected") => {
    setItems((all) => all.map((l) => (l.id === id ? { ...l, status } : l)));
    toast.success(`Request ${status.toLowerCase()}`);
  };
  const pending = items.filter((l) => l.status === "Pending").length;
  return (
    <AppShell role="admin" user="Hafiz Osman" title="Leave approvals" subtitle={`${pending} waiting for review`}>
      <div className="grid gap-4 md:grid-cols-2">
        {items.map((l) => (
          <Panel key={l.id}>
            <div className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-3">
              <Initials name={l.name} />
              <div className="min-w-0">
                <div className="truncate font-semibold">{l.name}</div>
                <div className="text-xs text-muted-foreground">{l.type} · {l.days} day{l.days > 1 ? "s" : ""}</div>
              </div>
              <StatusPill status={l.status} />
            </div>
            <div className="mt-4 rounded-xl bg-muted p-3 text-sm">
              <div className="font-medium">{l.from === l.to ? l.from : `${l.from} – ${l.to}`}</div>
              <div className="mt-1 text-muted-foreground">{l.reason}</div>
            </div>
            {l.status === "Pending" && (
              <div className="mt-4 grid grid-cols-2 gap-2">
                <button onClick={() => decide(l.id, "Rejected")} className="flex items-center justify-center gap-1.5 rounded-xl border py-2 text-sm font-semibold hover:bg-muted"><X className="size-4" /> Reject</button>
                <button onClick={() => decide(l.id, "Approved")} className="flex items-center justify-center gap-1.5 rounded-xl bg-gold py-2 text-sm font-semibold text-primary-foreground"><Check className="size-4" /> Approve</button>
              </div>
            )}
          </Panel>
        ))}
      </div>
    </AppShell>
  );
}
```

## `src/lib/working-hours.ts`

```ts
// Working hours carried over from the original MAMS app (lib/services/working_hours.dart).
export type DayHours = { start: string; end: string } | null;

// Index = JS getDay(): 0 Sunday … 6 Saturday
export const WORKING_HOURS: DayHours[] = [
  null,
  { start: "08:30", end: "17:30" },
  { start: "08:30", end: "17:30" },
  { start: "08:30", end: "17:30" },
  { start: "08:30", end: "17:30" },
  { start: "08:30", end: "17:30" },
  { start: "08:30", end: "12:30" },
];

export const DAY_NAMES = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

function toMinutes(hhmm: string) {
  const [h, m] = hhmm.split(":").map(Number);
  return (h ?? 0) * 60 + (m ?? 0);
}

export type CheckInStatus = "Present" | "Late" | "Closed";

/** Check-in after the scheduled start time is Late; Sunday is Closed. */
export function checkInStatus(date: Date): CheckInStatus {
  const hours = WORKING_HOURS[date.getDay()];
  if (!hours) return "Closed";
  return date.getHours() * 60 + date.getMinutes() > toMinutes(hours.start) ? "Late" : "Present";
}

export function formatHours(h: DayHours) {
  if (!h) return "Closed";
  const f = (t: string) => {
    const mins = toMinutes(t);
    const hr = Math.floor(mins / 60);
    const m = String(mins % 60).padStart(2, "0");
    return `${((hr + 11) % 12) + 1}:${m} ${hr < 12 ? "AM" : "PM"}`;
  };
  return `${f(h.start)} – ${f(h.end)}`;
}
```

## `src/lib/mock-data.ts`

```ts
// Sample data for the redesign preview. Replace with the real Firebase data when wiring up.
export type Attendance = { date: string; checkIn: string; checkOut: string | null; status: "Present" | "Late" | "Absent" | "Leave" };
export type Leave = { id: string; name: string; type: string; from: string; to: string; days: number; reason: string; status: "Pending" | "Approved" | "Rejected" };

export const currentStaff = {
  name: "Aisyah Rahman",
  role: "Software Engineer",
  department: "Engineering",
  staffId: "KS-0142",
  email: "aisyah@ksoft.dev",
  joinDate: "12 March 2024",
};

export const myAttendance: Attendance[] = [
  { date: "Fri, 4 Dec", checkIn: "8:24 AM", checkOut: "5:41 PM", status: "Present" },
  { date: "Thu, 3 Dec", checkIn: "8:47 AM", checkOut: "5:35 PM", status: "Late" },
  { date: "Wed, 2 Dec", checkIn: "8:19 AM", checkOut: "5:32 PM", status: "Present" },
  { date: "Tue, 1 Dec", checkIn: "—", checkOut: null, status: "Leave" },
  { date: "Mon, 30 Nov", checkIn: "8:28 AM", checkOut: "6:02 PM", status: "Present" },
  { date: "Sat, 28 Nov", checkIn: "8:30 AM", checkOut: "12:34 PM", status: "Present" },
];

export const leaveBalance = [
  { type: "Annual", used: 6, total: 14 },
  { type: "Medical", used: 2, total: 14 },
  { type: "Emergency", used: 1, total: 3 },
];

export const myLeaves: Leave[] = [
  { id: "l1", name: "Aisyah Rahman", type: "Annual", from: "21 Dec", to: "23 Dec", days: 3, reason: "Family trip to Langkawi", status: "Pending" },
  { id: "l2", name: "Aisyah Rahman", type: "Medical", from: "1 Dec", to: "1 Dec", days: 1, reason: "Fever", status: "Approved" },
  { id: "l3", name: "Aisyah Rahman", type: "Annual", from: "10 Oct", to: "11 Oct", days: 2, reason: "Personal matters", status: "Rejected" },
];

export const notifications = [
  { id: "n1", title: "Leave approved", body: "Your medical leave on 1 Dec was approved.", time: "2h ago" },
  { id: "n2", title: "Late check-in recorded", body: "You checked in at 8:47 AM on Thursday.", time: "4d ago" },
  { id: "n3", title: "Saturday half day", body: "Office closes at 12:30 PM this Saturday.", time: "5d ago" },
];

export const teamToday = [
  { name: "Aisyah Rahman", dept: "Engineering", checkIn: "8:24 AM", status: "Present" as const },
  { name: "Daniel Lim", dept: "Design", checkIn: "8:52 AM", status: "Late" as const },
  { name: "Priya Nair", dept: "Engineering", checkIn: "8:15 AM", status: "Present" as const },
  { name: "Hafiz Osman", dept: "Operations", checkIn: "8:29 AM", status: "Present" as const },
  { name: "Wei Jie Tan", dept: "Sales", checkIn: "—", status: "Leave" as const },
  { name: "Nurul Izzah", dept: "Finance", checkIn: "9:06 AM", status: "Late" as const },
  { name: "Arjun Mehta", dept: "Sales", checkIn: "—", status: "Absent" as const },
];

export const weekTrend = [
  { day: "Mon", present: 38, late: 4 },
  { day: "Tue", present: 36, late: 6 },
  { day: "Wed", present: 39, late: 2 },
  { day: "Thu", present: 35, late: 7 },
  { day: "Fri", present: 37, late: 3 },
  { day: "Sat", present: 22, late: 1 },
];

export const pendingLeaves: Leave[] = [
  { id: "p1", name: "Aisyah Rahman", type: "Annual", from: "21 Dec", to: "23 Dec", days: 3, reason: "Family trip to Langkawi", status: "Pending" },
  { id: "p2", name: "Daniel Lim", type: "Medical", from: "8 Dec", to: "9 Dec", days: 2, reason: "Dental surgery recovery", status: "Pending" },
  { id: "p3", name: "Nurul Izzah", type: "Emergency", from: "7 Dec", to: "7 Dec", days: 1, reason: "Family emergency", status: "Pending" },
  { id: "p4", name: "Wei Jie Tan", type: "Annual", from: "28 Dec", to: "31 Dec", days: 4, reason: "Year-end holiday", status: "Pending" },
];
```

## `src/lib/head.ts`

```ts
export function pageHead(title: string, description: string) {
  const t = `${title} · MAMS`;
  return {
    meta: [
      { title: t },
      { name: "description", content: description },
      { property: "og:title", content: t },
      { property: "og:description", content: description },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  };
}
```

## `src/lib/utils.ts`

```ts
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}
```
