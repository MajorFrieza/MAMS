# MAMS Modern: Design Spec

The visual system behind the redesigned MAMS (KSoft staff attendance), written so it can be rebuilt in Flutter. Every value here is taken from the MAMS Modern project.

**Concept:** "Your face is your time card." A premium tech look built from the KSoft logo, a black and gold circuit "M". Deep warm ink surfaces, gold highlights, warm off-white content areas, and a faint circuit grid for texture.

---

## 1. Color palette

### Core
| Token | Hex | Use |
|---|---|---|
| Background | `#FCFAF6` | App background (warm off-white) |
| Foreground | `#15110D` | Main text |
| Card | `#FFFFFF` | Cards, panels, inputs |
| Primary (Gold) | `#D29922` | Key actions, focus rings, active states, notification dot |
| On Primary | `#120F0B` | Text and icons on gold |
| Secondary (Ink) | `#1A1510` | Avatar backgrounds, dark chips |
| On Secondary | `#F8F5EE` | Text on ink |
| Muted | `#F3F0E9` | Segmented control track, subtle fills |
| Muted text | `#69625A` | Subtitles, hints, labels |
| Accent | `#F8EACA` | Icon tiles, "Pending" pill background |
| On Accent | `#442E09` | Text and icons on accent |
| Border | `#E5E1D9` | Card borders, dividers, input borders |

### Status
| Token | Hex | Use |
|---|---|---|
| Success | `#269E5F` | Present, Approved |
| Warning | `#E78B30` | Late |
| Destructive | `#DE3C37` | Absent, Rejected, errors |

### Dark surfaces (sidebar, bottom nav, hero cards)
| Token | Hex | Use |
|---|---|---|
| Sidebar | `#120F0B` | Sidebar and mobile bottom nav background |
| Sidebar text | `#E8E4DD` | Default nav text |
| Sidebar gold | `#DDA734` | Active nav item fill, small uppercase labels, "Live" dot |
| Sidebar raised | `#231E19` | Hover state, user card in sidebar |
| Sidebar strong text | `#FBF8F1` | Headings and names on dark |
| Sidebar border | `#2D2823` | Borders on dark surfaces |

### Gradients
- **Gold gradient** (primary buttons, highlighted words): 135°, `#E1B850` → `#C68206`
- **Ink gradient** (hero card, login side panel): radial from top-left, `#2C251C` → `#0E0A07` at 60%

### Chart colors (in order)
`#D29922` gold, `#269E5F` green, `#E78B30` orange, `#DE3C37` red, `#3A342D` dark grey

---

## 2. Typography

Two Google Fonts:
- **Space Grotesk** (500, 600, 700): headings, numbers, clock, stat values, button labels on big CTAs. Gives it the tech feel.
- **Manrope** (400, 500, 600, 700): body text, labels, nav, form fields.

| Style | Font | Size | Weight | Notes |
|---|---|---|---|---|
| Hero headline (login) | Space Grotesk | 48 | 700 | Line height 1.05, key words in gold gradient |
| Live clock | Space Grotesk | 48 mobile / 60 desktop | 700 | Tabular figures |
| Page title | Space Grotesk | 20 mobile / 24 desktop | 700 | In the top header |
| Screen heading | Space Grotesk | 30 | 700 | e.g. "Welcome back" |
| Stat value | Space Grotesk | 24 | 700 | |
| Panel title | Space Grotesk | 16 | 600 | |
| Body | Manrope | 14 | 400–500 | |
| Small / hint | Manrope | 12 | 400 | Muted text color |
| Overline label | Manrope | 11–12 | 600 | UPPERCASE, letter spacing 0.2–0.3em, gold on dark |
| Nav label (mobile) | Manrope | 11 | 500 | Under the icon |

---

## 3. Shape, spacing and elevation

**Corner radius** (base 14px):
| Element | Radius |
|---|---|
| Small chips, icon tiles | 8 |
| Buttons, inputs, nav items | 12 |
| Cards / panels / stats | 16 |
| Hero card | 24 |
| Pills, avatars, dots | fully round |

**Spacing:** 4px grid. Common values: 4, 8, 12, 16, 20, 24, 32.
- Page padding: 16 mobile, 32 desktop
- Card padding: 20 (stats: 16)
- Gap between cards: 16–24
- Content max width on desktop: 1152px

**Shadows:**
- **Soft** (all cards): `0 1px 2px` black at 6% + `0 8px 24px -12px` black at 14%
- **Gold glow** (hero card, primary button, mobile nav): `0 14px 40px -14px` gold `#D29922` at 60%

**Circuit grid texture:** 1px gold lines (12% opacity) every 32px in both directions, overlaid at 30–40% opacity on ink surfaces. Echoes the circuit lines in the logo.

---

## 4. Layout and navigation

**Desktop (≥ 1024px):**
- Fixed 260px dark sidebar on the left: logo + "MAMS" + gold overline ("STAFF PORTAL" / "ADMIN CONSOLE"), nav list, user card pinned at the bottom with sign-out.
- Active nav item: gold fill `#DDA734` with dark text, radius 12.
- Sticky top header with a frosted background (85% background + blur): page title + subtitle on the left, notification bell (with gold dot) on the right.

**Mobile (< 1024px):**
- No sidebar. Logo appears next to the page title in the header, sign-out button added beside the bell.
- **Floating bottom nav**: dark `#120F0B` bar, 12px from the screen edges, radius 16, gold glow shadow. Icon (20px) above label. Active tab gets the gold fill.
- Leave ~96px bottom padding on content so the nav doesn't cover it.

**Navigation items:**
- Staff: Clock in (fingerprint icon), Leave (calendar), Profile (user)
- Admin: Overview (dashboard), Approvals (clipboard check)

Icons are from the Lucide set (outline, 16–20px). In Flutter, the `lucide_icons` package matches them exactly.

---

## 5. Components

**Primary button:** gold gradient fill, dark text (`#120F0B`), height 44 (big CTA: ~56 with 18px Space Grotesk label), radius 12–16, gold glow shadow. Lifts 2px on hover/press.

**Secondary button (on dark):** transparent, 1px `#2D2823` border, radius 12, hover fill `#120F0B`.

**Icon button:** 40×40, white card fill, 1px border, radius 12.

**Input:** height 44, white fill, 1px `#E5E1D9` border, radius 12, gold focus ring.

**Segmented control (Staff / Admin on login):** muted `#F3F0E9` track with 4px padding, selected segment is a white card with soft shadow.

**Panel / card:** white, 1px border, radius 16, padding 20, soft shadow. Optional header row with Space Grotesk 16/600 title and a trailing action.

**Stat tile:** uppercase 12px muted label top-left, 32×32 accent icon tile (`#F8EACA` with `#442E09` icon, radius 8) top-right, value below in Space Grotesk 24/700, hint in 12px muted.

**Status pill:** fully round, 10px horizontal / 2px vertical padding, 12px semibold text, a 6px dot in the text color, 1px ring.
| Status | Background | Text | Ring |
|---|---|---|---|
| Present / Approved | Success at 12% | `#269E5F` | Success at 25% |
| Late | Warning at 15% | `#442E09` | Warning at 30% |
| Pending | `#F8EACA` | `#442E09` | Gold at 30% |
| Leave | `#F3F0E9` | `#69625A` | Border |
| Absent / Rejected | Destructive at 10% | `#DE3C37` | Destructive at 25% |

**Avatar initials:** 36px circle, ink `#1A1510` fill, gold initials in Space Grotesk 12/600.

---

## 6. Screens

**Sign in**
- Desktop: split screen. Left side (≈55%) is the ink gradient with circuit grid, logo top-left, and at the bottom: gold overline "KSOFT ATTENDANCE", headline "Your face is your **time card.**" (last words in gold gradient), a one-line description, and three feature tiles (Face check-in, Late detection, Location verified).
- Right side: "Welcome back" heading, Staff/Admin segmented control, Staff ID + Password fields, full-width gold "Sign in as staff →" button.
- Mobile: only the form, with the logo above the heading.

**Staff · Clock in (home)**
- Greeting title "Hi, {first name}" with today's date as the subtitle.
- **Hero card** (ink gradient, circuit grid, gold glow, radius 24): pulsing gold "LIVE" overline, large live clock with seconds, today's working hours and location status ("KSoft HQ · in range"), then a big gold "Check in with face" button.
- Tapping it opens a face-scan view with a gold scan line sweeping up and down (2.4s loop).
- After check-in the button becomes a raised dark row: "Checked in at 8:24 AM", a status pill (Present or Late), and a "Check out" button.
- Beside / below: two stat tiles (days present this month, late count), a Notifications panel, and recent attendance with status pills.
- Late rule: check-in after 8:30 AM is Late. Hours Mon–Fri 8:30–17:30, Sat 8:30–12:30, Sun closed.

**Staff · Leave**
- Leave balance tiles (per leave type), an apply-for-leave form, and a list of past requests with status pills.

**Staff · Profile**
- Profile details card (avatar initials, name, staff ID, department, join date) and the weekly working-hours table.

**Admin · Overview**
- Today's stat tiles (present, late, on leave, absent), a weekly attendance bar chart using the chart colors, and a live list of who has checked in with time and status pill.

**Admin · Approvals**
- List of leave requests as cards: staff avatar + name, leave type, dates, reason, status pill, and Approve (gold) / Reject (outline, red text) buttons.

---

## 7. Motion
- Buttons lift 2px on hover/press (150–200ms ease).
- Arrow icon in the sign-in button nudges 2px right on hover.
- "Live" dot pulses.
- Face scan line sweeps from 8% to 88% of the frame height and back, 2.4s ease-in-out, looping.
- Header uses a backdrop blur when content scrolls under it.

---

## 8. Flutter starter theme

```dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class MamsColors {
  static const background = Color(0xFFFCFAF6);
  static const foreground = Color(0xFF15110D);
  static const card = Color(0xFFFFFFFF);
  static const gold = Color(0xFFD29922);
  static const onGold = Color(0xFF120F0B);
  static const ink = Color(0xFF1A1510);
  static const onInk = Color(0xFFF8F5EE);
  static const muted = Color(0xFFF3F0E9);
  static const mutedText = Color(0xFF69625A);
  static const accent = Color(0xFFF8EACA);
  static const onAccent = Color(0xFF442E09);
  static const border = Color(0xFFE5E1D9);
  static const success = Color(0xFF269E5F);
  static const warning = Color(0xFFE78B30);
  static const danger = Color(0xFFDE3C37);

  static const sidebar = Color(0xFF120F0B);
  static const sidebarText = Color(0xFFE8E4DD);
  static const sidebarGold = Color(0xFFDDA734);
  static const sidebarRaised = Color(0xFF231E19);
  static const sidebarStrong = Color(0xFFFBF8F1);
  static const sidebarBorder = Color(0xFF2D2823);

  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFFE1B850), Color(0xFFC68206)],
  );
  static const inkGradient = RadialGradient(
    center: Alignment.topLeft, radius: 1.2, stops: [0, 0.6],
    colors: [Color(0xFF2C251C), Color(0xFF0E0A07)],
  );
}

class MamsShadows {
  static final soft = [
    BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: Colors.black.withOpacity(0.14), blurRadius: 24, spreadRadius: -12, offset: const Offset(0, 8)),
  ];
  static final gold = [
    BoxShadow(color: MamsColors.gold.withOpacity(0.6), blurRadius: 40, spreadRadius: -14, offset: const Offset(0, 14)),
  ];
}

ThemeData mamsTheme() {
  final body = GoogleFonts.manropeTextTheme();
  final display = GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700, color: MamsColors.foreground);

  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: MamsColors.background,
    colorScheme: const ColorScheme.light(
      primary: MamsColors.gold,
      onPrimary: MamsColors.onGold,
      secondary: MamsColors.ink,
      onSecondary: MamsColors.onInk,
      surface: MamsColors.card,
      onSurface: MamsColors.foreground,
      error: MamsColors.danger,
      outline: MamsColors.border,
    ),
    textTheme: body.copyWith(
      displayLarge: display.copyWith(fontSize: 48, height: 1.05),
      headlineMedium: display.copyWith(fontSize: 30),
      titleLarge: display.copyWith(fontSize: 22),
      titleMedium: display.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
    ).apply(bodyColor: MamsColors.foreground, displayColor: MamsColors.foreground),
    cardTheme: CardThemeData(
      color: MamsColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: MamsColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MamsColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: MamsColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: MamsColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: MamsColors.gold, width: 2)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MamsColors.sidebar,
      indicatorColor: MamsColors.sidebarGold,
      labelTextStyle: WidgetStateProperty.all(GoogleFonts.manrope(fontSize: 11, fontWeight: FontWeight.w500, color: MamsColors.sidebarText)),
    ),
  );
}
```

**Gold gradient button** (Material buttons can't take a gradient, so wrap one):

```dart
class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: MamsColors.goldGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: MamsShadows.gold,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: SizedBox(
            height: 48,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, color: MamsColors.onGold), const SizedBox(width: 10)],
              Text(label, style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w600, fontSize: 16, color: MamsColors.onGold)),
            ]),
          ),
        ),
      ),
    );
  }
}
```

**Packages:** `google_fonts`, `lucide_icons`, and `fl_chart` for the admin weekly chart.

**Responsive rule:** use `LayoutBuilder`. Width ≥ 1024 shows a `NavigationRail`-style dark sidebar (260px). Below that, show the floating dark bottom nav.
