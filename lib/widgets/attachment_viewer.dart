import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/language.dart';
import '../services/leave_attachments.dart';
import 'attendance_row.dart' show EmptyState;
import 'ui/ui.dart';

/// Opens a leave request's attachment.
///
/// New requests store the file in Firestore ([attachmentId]); requests made
/// before that kept a download link ([legacyUrl]), which opens in the browser.
Future<void> openLeaveAttachment(
  BuildContext context, {
  required DocumentReference leaveRef,
  String? attachmentId,
  String? legacyUrl,
  String? name,
}) async {
  if (attachmentId != null) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AttachmentViewerPage(
          leaveRef: leaveRef,
          attachmentId: attachmentId,
          title: name ?? tr('Attachment'),
        ),
      ),
    );
    return;
  }
  if (legacyUrl != null) {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(Uri.parse(legacyUrl), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(tr('Could not open attachment'))));
  }
}

/// Full-screen viewer: pinch-zoom for photos, page preview for PDFs.
class AttachmentViewerPage extends StatefulWidget {
  const AttachmentViewerPage({
    super.key,
    required this.leaveRef,
    required this.attachmentId,
    required this.title,
  });

  final DocumentReference leaveRef;
  final String attachmentId;
  final String title;

  @override
  State<AttachmentViewerPage> createState() => _AttachmentViewerPageState();
}

class _AttachmentViewerPageState extends State<AttachmentViewerPage> {
  late final Future<StoredAttachment> _file =
      LeaveAttachments.load(widget.leaveRef, widget.attachmentId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<StoredAttachment>(
        future: _file,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: EmptyState(
                icon: LucideIcons.fileX,
                title: tr('Could not open this attachment'),
                message: snap.error.toString(),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final file = snap.data!;

          if (file.isPdf) {
            return PdfPreview(
              build: (_) async => file.bytes,
              pdfFileName: file.name,
              allowPrinting: true,
              allowSharing: true,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              pdfPreviewPageDecoration: BoxDecoration(
                color: Colors.white,
                boxShadow: MamsShadows.soft,
              ),
              scrollViewDecoration: BoxDecoration(color: MamsColors.muted),
              loadingWidget: const CircularProgressIndicator(),
              onError: (context, error) => EmptyState(
                icon: LucideIcons.fileX,
                title: tr('This PDF could not be displayed'),
                message: '$error',
              ),
            );
          }

          return ColoredBox(
            color: MamsColors.sidebar,
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Image.memory(
                  file.bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => EmptyState(
                    icon: LucideIcons.imageOff,
                    title: tr('This image could not be displayed'),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
