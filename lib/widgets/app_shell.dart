import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/appearance.dart';
import '../services/language.dart';
import 'ui/ui.dart';

/// One tab in the app shell (sidebar item on desktop, bottom nav tab on mobile).
class ShellDestination {
  const ShellDestination({
    required this.icon,
    required this.label,
    required this.title,
    required this.child,
    this.subtitle,
    this.action,
    this.shortTitle,
  });

  final IconData icon;

  /// Short nav label, e.g. "Leave".
  final String label;

  /// Page title shown in the header, e.g. "Hi, Aisyah".
  final String title;

  /// A shorter title for phones, where the header is narrow.
  final String? shortTitle;
  final String? subtitle;
  final Widget child;

  /// A button in the header for this page, e.g. "Monthly report". Shown with
  /// its label on desktop and as an icon on phones.
  final ({String label, IconData icon, VoidCallback onPressed})? action;
}

/// The MAMS logo. Its black strokes vanish on dark backgrounds, so pass
/// `onDark: true` there to put it on a light badge.
class MamsLogo extends StatelessWidget {
  const MamsLogo({super.key, this.size = 36, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/images/logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    if (!onDark && !MamsColors.dark) return image;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        color: MamsColors.sidebarStrong,
        borderRadius: BorderRadius.circular(MamsRadius.control),
      ),
      child: image,
    );
  }
}

/// Responsive frame for the staff portal and admin console.
///
/// Width >= 1024: fixed dark sidebar (logo, nav, user card) and a top header.
/// Narrower: header with logo, bell and sign-out, plus a floating dark
/// bottom nav. Tabs live in an [IndexedStack] so each keeps its state.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.portalLabel,
    required this.destinations,
    required this.userName,
    required this.userSubtitle,
    required this.onSignOut,
    this.onNotifications,
    this.hasUnreadNotifications = false,
    this.bellOpensTab,
    this.initialIndex = 0,
  });

  /// Gold overline under "MAMS", e.g. "STAFF PORTAL" or "ADMIN CONSOLE".
  final String portalLabel;
  final List<ShellDestination> destinations;
  final String userName;
  final String userSubtitle;
  final VoidCallback onSignOut;

  /// Shows the bell when set.
  final VoidCallback? onNotifications;
  final bool hasUnreadNotifications;

  /// Instead of [onNotifications], the bell switches to this tab (e.g. the
  /// admin's Approvals tab).
  final int? bellOpensTab;
  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialIndex;

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final desktop = MamsSpace.isDesktop(context);
    final current = widget.destinations[_index];
    final bellTab = widget.bellOpensTab;
    final onBell = widget.onNotifications ?? (bellTab == null ? null : () => _select(bellTab));
    final content = IndexedStack(
      index: _index,
      children: [for (final d in widget.destinations) d.child],
    );

    if (desktop) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Sidebar(
              portalLabel: widget.portalLabel,
              destinations: widget.destinations,
              selected: _index,
              onSelect: _select,
              userName: widget.userName,
              userSubtitle: widget.userSubtitle,
              onSignOut: widget.onSignOut,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    destination: current,
                    desktop: true,
                    onNotifications: onBell,
                    hasUnread: widget.hasUnreadNotifications,
                    onSignOut: widget.onSignOut,
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: MamsSpace.contentMaxWidth,
                        ),
                        child: content,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  destination: current,
                  desktop: false,
                  onNotifications: onBell,
                  hasUnread: widget.hasUnreadNotifications,
                  onSignOut: widget.onSignOut,
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: MamsSpace.mobileNavClearance +
                          MediaQuery.paddingOf(context).bottom,
                    ),
                    child: content,
                  ),
                ),
              ],
            ),
            Positioned(
              left: MamsSpace.md,
              right: MamsSpace.md,
              bottom: MamsSpace.md + MediaQuery.paddingOf(context).bottom,
              child: _BottomNav(
                destinations: widget.destinations,
                selected: _index,
                onSelect: _select,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.destination,
    required this.desktop,
    required this.onNotifications,
    required this.hasUnread,
    required this.onSignOut,
  });

  final ShellDestination destination;
  final bool desktop;
  final VoidCallback? onNotifications;
  final bool hasUnread;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final pad = desktop ? MamsSpace.xxxl : MamsSpace.lg;
    return Container(
      padding: EdgeInsets.fromLTRB(pad, MamsSpace.lg, pad, MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.background.withValues(alpha: 0.85),
        border: Border(bottom: BorderSide(color: MamsColors.border)),
      ),
      child: Row(
        children: [
          if (!desktop) ...[
            const MamsLogo(size: 36),
            const SizedBox(width: MamsSpace.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  desktop
                      ? destination.title
                      : (destination.shortTitle ?? destination.title),
                  style: MamsText.display(size: desktop ? 24 : 20),
                  overflow: TextOverflow.ellipsis,
                ),
                if (destination.subtitle != null)
                  Text(
                    destination.subtitle!,
                    style: MamsText.body(
                      size: 13,
                      weight: FontWeight.w400,
                      color: MamsColors.mutedText,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (destination.action case final action?) ...[
            if (desktop)
              OutlinedButton.icon(
                onPressed: action.onPressed,
                icon: Icon(action.icon, size: 18),
                label: Text(action.label),
              )
            else
              MamsIconButton(
                icon: action.icon,
                tooltip: action.label,
                onPressed: action.onPressed,
              ),
            const SizedBox(width: MamsSpace.sm),
          ],
          if (desktop)
            MamsIconButton(
              icon: MamsColors.dark ? LucideIcons.sun : LucideIcons.moon,
              tooltip: MamsColors.dark ? tr('Light mode') : tr('Dark mode'),
              onPressed: Appearance.toggle,
            ),
          if (desktop) ...[
            const SizedBox(width: MamsSpace.sm),
            MamsIconButton(
              icon: LucideIcons.languages,
              tooltip: Language.other.label,
              onPressed: Language.toggle,
            ),
          ],
          if (onNotifications != null) ...[
            if (desktop) const SizedBox(width: MamsSpace.sm),
            MamsIconButton(
              icon: LucideIcons.bell,
              tooltip: tr('Notifications'),
              onPressed: onNotifications,
              showDot: hasUnread,
            ),
          ],
          if (!desktop) ...[
            if (onNotifications != null) const SizedBox(width: MamsSpace.sm),
            // Phones have little room: dark mode, language and sign out share one menu.
            Builder(
              builder: (context) => MamsIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: tr('More'),
                onPressed: () => _showMore(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showMore(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final topLeft = box.localToGlobal(Offset(0, box.size.height + 6), ancestor: overlay);
    final dark = MamsColors.dark;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(topLeft.dx, topLeft.dy, MamsSpace.lg, 0),
      color: MamsColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamsRadius.control),
        side: BorderSide(color: MamsColors.border),
      ),
      items: [
        PopupMenuItem(
          value: 'theme',
          child: _MenuRow(
            icon: dark ? LucideIcons.sun : LucideIcons.moon,
            label: dark ? tr('Light mode') : tr('Dark mode'),
          ),
        ),
        PopupMenuItem(
          value: 'language',
          child: _MenuRow(icon: LucideIcons.languages, label: Language.other.label),
        ),
        PopupMenuItem(
          value: 'signOut',
          child: _MenuRow(icon: LucideIcons.logOut, label: tr('Sign out')),
        ),
      ],
    );
    if (choice == 'theme') await Appearance.toggle();
    if (choice == 'language') await Language.toggle();
    if (choice == 'signOut') onSignOut();
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: MamsColors.foreground),
        const SizedBox(width: MamsSpace.md),
        Text(label, style: MamsText.body(weight: FontWeight.w600)),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.portalLabel,
    required this.destinations,
    required this.selected,
    required this.onSelect,
    required this.userName,
    required this.userSubtitle,
    required this.onSignOut,
  });

  final String portalLabel;
  final List<ShellDestination> destinations;
  final int selected;
  final ValueChanged<int> onSelect;
  final String userName;
  final String userSubtitle;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: MamsSpace.sidebarWidth,
      decoration: const BoxDecoration(
        color: MamsColors.sidebar,
        border: Border(right: BorderSide(color: MamsColors.sidebarBorder)),
      ),
      padding: const EdgeInsets.all(MamsSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, MamsSpace.xxl),
            child: Row(
              children: [
                const MamsLogo(size: 40, onDark: true),
                const SizedBox(width: MamsSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MAMS',
                        style: MamsText.display(size: 18, color: MamsColors.sidebarStrong),
                      ),
                      Text(portalLabel.toUpperCase(), style: MamsText.overline()),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < destinations.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _SidebarItem(
                destination: destinations[i],
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(MamsSpace.md),
            decoration: BoxDecoration(
              color: MamsColors.sidebarRaised,
              borderRadius: BorderRadius.circular(MamsRadius.control),
              border: Border.all(color: MamsColors.sidebarBorder),
            ),
            child: Row(
              children: [
                AvatarInitials(userName),
                const SizedBox(width: MamsSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        style: MamsText.body(
                          weight: FontWeight.w600,
                          color: MamsColors.sidebarStrong,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        userSubtitle,
                        style: MamsText.body(
                          size: 12,
                          weight: FontWeight.w400,
                          color: MamsColors.sidebarText.withValues(alpha: 0.7),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('Sign out'),
                  onPressed: onSignOut,
                  icon: const Icon(LucideIcons.logOut, size: 18),
                  color: MamsColors.sidebarText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? MamsColors.onGold : MamsColors.sidebarText;
    return Material(
      color: selected ? MamsColors.sidebarGold : Colors.transparent,
      borderRadius: BorderRadius.circular(MamsRadius.control),
      child: InkWell(
        // A new InkWell when selection changes, so the dark hover highlight
        // from before the click doesn't stay painted over the gold.
        key: ValueKey(selected),
        borderRadius: BorderRadius.circular(MamsRadius.control),
        // Only a faint tint on the selected (gold) item; a dark fill would hide its label.
        hoverColor: selected ? MamsColors.onGold.withValues(alpha: 0.08) : MamsColors.sidebarRaised,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(destination.icon, size: 18, color: fg),
              const SizedBox(width: MamsSpace.md),
              Text(
                destination.label,
                style: MamsText.body(
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  final List<ShellDestination> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: MamsColors.sidebar,
        borderRadius: BorderRadius.circular(MamsRadius.card),
        boxShadow: MamsShadows.gold,
      ),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(
              child: _BottomNavItem(
                destination: destinations[i],
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? MamsColors.onGold : MamsColors.sidebarText;
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: Material(
        color: selected ? MamsColors.sidebarGold : Colors.transparent,
        borderRadius: BorderRadius.circular(MamsRadius.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(MamsRadius.control),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(destination.icon, size: 20, color: fg),
                const SizedBox(height: 3),
                Text(
                  destination.label,
                  style: MamsText.body(size: 11, weight: FontWeight.w500, color: fg),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
