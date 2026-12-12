import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../theme/mams_theme.dart';

enum MamsStatus { present, approved, late, pending, leave, absent, rejected }

/// Rounded status pill with a dot (spec section 5, "Status pill").
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.label, this.onDark = false});

  /// Builds a pill from a status string stored in Firestore, e.g. "Late",
  /// "approved", "On Leave". Unknown values fall back to [MamsStatus.pending].
  factory StatusPill.fromText(String text, {Key? key, bool onDark = false}) =>
      StatusPill(parse(text), key: key, label: text, onDark: onDark);

  final MamsStatus status;

  /// Text to show. Defaults to the status name, capitalized.
  final String? label;

  /// On dark surfaces the tinted background is laid over white so the pill
  /// stays readable.
  final bool onDark;

  static MamsStatus parse(String text) {
    final t = text.toLowerCase();
    if (t.contains('reject')) return MamsStatus.rejected;
    if (t.contains('approv')) return MamsStatus.approved;
    if (t.contains('late')) return MamsStatus.late;
    if (t.contains('absent')) return MamsStatus.absent;
    if (t.contains('leave')) return MamsStatus.leave;
    if (t.contains('present') || t.contains('on time')) return MamsStatus.present;
    return MamsStatus.pending;
  }

  ({Color bg, Color fg, Color ring}) get _colors => switch (status) {
        MamsStatus.present || MamsStatus.approved => (
            bg: MamsColors.success.withValues(alpha: 0.12),
            fg: MamsColors.success,
            ring: MamsColors.success.withValues(alpha: 0.25),
          ),
        MamsStatus.late => (
            bg: MamsColors.warning.withValues(alpha: 0.15),
            fg: MamsColors.onAccent,
            ring: MamsColors.warning.withValues(alpha: 0.30),
          ),
        MamsStatus.pending => (
            bg: MamsColors.accent,
            fg: MamsColors.onAccent,
            ring: MamsColors.gold.withValues(alpha: 0.30),
          ),
        MamsStatus.leave => (
            bg: MamsColors.muted,
            fg: MamsColors.mutedText,
            ring: MamsColors.border,
          ),
        MamsStatus.absent || MamsStatus.rejected => (
            bg: MamsColors.danger.withValues(alpha: 0.10),
            fg: MamsColors.danger,
            ring: MamsColors.danger.withValues(alpha: 0.25),
          ),
      };

  @override
  Widget build(BuildContext context) {
    final c = _colors;
    // Labels are often the status stored in Firestore, which is in English.
    final text = tr(label ?? '${status.name[0].toUpperCase()}${status.name.substring(1)}');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: onDark ? Color.alphaBlend(c.bg, MamsColors.card) : c.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.ring),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c.fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(text, style: MamsText.body(size: 12, weight: FontWeight.w600, color: c.fg)),
        ],
      ),
    );
  }
}

/// Small square tile holding an icon on the accent color.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 32});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: MamsColors.accent,
        borderRadius: BorderRadius.circular(MamsRadius.chip),
      ),
      child: Icon(icon, size: size * 0.5, color: MamsColors.onAccent),
    );
  }
}

/// Stat tile: uppercase label, icon tile, big value, muted hint.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.hint,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.card,
        borderRadius: BorderRadius.circular(MamsRadius.card),
        border: Border.all(color: MamsColors.border),
        boxShadow: MamsShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    style: MamsText.body(
                      size: 12,
                      weight: FontWeight.w600,
                      color: MamsColors.mutedText,
                    ).copyWith(letterSpacing: 0.6),
                  ),
                ),
              ),
              const SizedBox(width: MamsSpace.sm),
              IconTile(icon),
            ],
          ),
          const SizedBox(height: MamsSpace.sm),
          Text(value, style: MamsText.display(size: 24)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText)),
          ],
        ],
      ),
    );
  }
}

/// Circle with gold initials on ink.
class AvatarInitials extends StatelessWidget {
  const AvatarInitials(this.name, {super.key, this.size = 36});

  final String name;
  final double size;

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: MamsColors.sidebar, shape: BoxShape.circle),
      child: Text(
        initialsOf(name),
        style: MamsText.display(
          size: size / 3,
          weight: FontWeight.w600,
          color: MamsColors.sidebarGold,
        ),
      ),
    );
  }
}

/// Pulsing gold dot, used next to the "LIVE" overline.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 8});

  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2.5,
      height: s * 2.5,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: s + s * 1.5 * _c.value,
              height: s + s * 1.5 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: MamsColors.sidebarGold.withValues(alpha: 0.5 * (1 - _c.value)),
              ),
            ),
            Container(
              width: s,
              height: s,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: MamsColors.sidebarGold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-or-more option segmented control (e.g. Staff / Admin on sign in).
class MamsSegmented<T> extends StatelessWidget {
  const MamsSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: MamsColors.muted,
        borderRadius: BorderRadius.circular(MamsRadius.control),
      ),
      child: Row(
        children: [
          for (final entry in options.entries)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(entry.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: entry.key == value ? MamsColors.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(MamsRadius.control - 3),
                    boxShadow: entry.key == value ? MamsShadows.soft : null,
                  ),
                  child: Text(
                    entry.value,
                    style: MamsText.body(
                      weight: FontWeight.w600,
                      color: entry.key == value
                          ? MamsColors.foreground
                          : MamsColors.mutedText,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
