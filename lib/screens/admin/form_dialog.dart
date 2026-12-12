import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../widgets/ui/ui.dart';

/// Shared dialog frame: title, fields with spacing, error line and actions.
class AdminFormDialog extends StatelessWidget {
  const AdminFormDialog({
    super.key,
    required this.title,
    required this.formKey,
    required this.busy,
    required this.error,
    required this.submitLabel,
    required this.onSubmit,
    required this.fields,
    this.subtitle,
    this.secondaryAction,
  });

  final String title;
  final String? subtitle;
  final GlobalKey<FormState> formKey;
  final bool busy;
  final String? error;
  final String submitLabel;
  final VoidCallback onSubmit;
  final List<Widget> fields;

  /// Optional extra action shown before Cancel (for example "Remove").
  final Widget? secondaryAction;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg, vertical: MamsSpace.xxl),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: MamsText.display(size: 20)),
          if (subtitle != null)
            Text(
              subtitle!,
              style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < fields.length; i++) ...[
                  if (i > 0) const SizedBox(height: MamsSpace.md),
                  fields[i],
                ],
                if (error != null) ...[
                  const SizedBox(height: MamsSpace.md),
                  Text(
                    error!,
                    style: MamsText.body(size: 13, weight: FontWeight.w500, color: MamsColors.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (secondaryAction != null) secondaryAction!,
        TextButton(onPressed: busy ? null : () => Navigator.of(context).pop(), child: Text(tr('Cancel'))),
        GoldButton(label: submitLabel, loading: busy, onPressed: onSubmit),
      ],
    );
  }
}
