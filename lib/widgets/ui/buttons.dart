import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/mams_theme.dart';

/// Lifts its child 2px while hovered or pressed (spec section 7).
class _Lift extends StatefulWidget {
  const _Lift({required this.enabled, required this.builder});

  final bool enabled;
  final Widget Function(BuildContext context, bool active) builder;

  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && (_hover || _pressed);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          offset: Offset(0, active ? -0.04 : 0),
          child: widget.builder(context, active),
        ),
      ),
    );
  }
}

/// Primary action: gold gradient, dark label, gold glow.
///
/// Pass `onPressed: null` to disable it, and `loading: true` to show a spinner.
/// `large` gives the ~56px CTA used for "Check in with face".
class GoldButton extends StatelessWidget {
  const GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingArrow = false,
    this.loading = false,
    this.large = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool trailingArrow;
  final bool loading;
  final bool large;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(large ? MamsRadius.card : MamsRadius.control);
    final labelStyle = MamsText.display(
      size: large ? 18 : 15,
      weight: FontWeight.w600,
      color: MamsColors.onGold,
    );

    return _Lift(
      enabled: enabled,
      builder: (context, active) {
        final content = Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: MamsColors.onGold,
                ),
              )
            else if (icon != null)
              Icon(icon, size: large ? 22 : 18, color: MamsColors.onGold),
            if (loading || icon != null) const SizedBox(width: 10),
            Flexible(
              child: Text(label, style: labelStyle, overflow: TextOverflow.ellipsis),
            ),
            if (trailingArrow) ...[
              AnimatedPadding(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.only(left: active ? 10 : 8),
                child: const Icon(LucideIcons.arrowRight, size: 18, color: MamsColors.onGold),
              ),
            ],
          ],
        );

        return Opacity(
          opacity: enabled || loading ? 1 : 0.5,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: MamsColors.goldGradient,
              borderRadius: radius,
              boxShadow: enabled ? MamsShadows.gold : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: radius,
                onTap: enabled ? onPressed : null,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: large ? 56 : 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Outline button for dark surfaces (spec: "Secondary button (on dark)").
class InkOutlineButton extends StatelessWidget {
  const InkOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: MamsColors.sidebarStrong,
        side: const BorderSide(color: MamsColors.sidebarBorder),
        backgroundColor: Colors.transparent,
      ).copyWith(
        overlayColor: WidgetStateProperty.all(MamsColors.sidebar),
      ),
    );
  }
}

/// Destructive outline button, e.g. "Reject" on approvals.
class DangerOutlineButton extends StatelessWidget {
  const DangerOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(foregroundColor: MamsColors.danger);
    if (icon == null) {
      return OutlinedButton(onPressed: onPressed, style: style, child: Text(label));
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

/// 40x40 square icon button: white fill, border, radius 12. Optional gold dot.
class MamsIconButton extends StatelessWidget {
  const MamsIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.showDot = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: MamsColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MamsRadius.control),
        side: const BorderSide(color: MamsColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(MamsRadius.control),
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 18, color: MamsColors.foreground),
              if (showDot)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: MamsColors.gold,
                      shape: BoxShape.circle,
                      border: Border.all(color: MamsColors.card, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
