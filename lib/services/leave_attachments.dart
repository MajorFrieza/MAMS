import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'language.dart';

/// Leave attachments (medical certificates etc.) stored in Firestore.
///
/// The project runs on Firebase's free Spark plan, which has no Cloud
/// Storage, so each file is kept as raw bytes in its own document:
///
///   users/{uid}/leaveRequests/{requestId}/attachments/{attachmentId}
///     { name, contentType, size, data: Blob, createdAt }
///
/// A Firestore document can hold at most 1 MiB, so files must be under
/// [maxBytes]. Photos are resized and re-encoded as JPEG to fit; PDFs can't be
/// shrunk here and are rejected if too large.
class LeaveAttachments {
  LeaveAttachments._();

  /// Leaves room for the other fields inside the 1 MiB document limit.
  static const int maxBytes = 900 * 1024;

  /// Biggest file we'll even try to read (a phone photo can be 10+ MB).
  static const int maxPickBytes = 25 * 1024 * 1024;

  static const allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Turns a picked file into something that fits in Firestore.
  /// Throws [AttachmentException] with a message for the user if it can't.
  static Future<PreparedAttachment> prepare(PlatformFile file) async {
    final bytes = file.bytes;
    if (bytes == null) {
      throw AttachmentException(tr('Could not read the file. Please pick it again.'));
    }
    final ext = (file.extension ?? file.name.split('.').last).toLowerCase();

    if (ext == 'pdf') {
      if (bytes.length > maxBytes) {
        throw AttachmentException(
          tr(
            'This PDF is {size}. The limit is {limit}. '
            'Try scanning at a lower quality, or attach a photo instead.',
            {'size': formatSize(bytes.length), 'limit': formatSize(maxBytes)},
          ),
        );
      }
      return PreparedAttachment(name: file.name, contentType: 'application/pdf', bytes: bytes);
    }

    if (ext == 'jpg' || ext == 'jpeg' || ext == 'png') {
      // Small enough already: keep the original untouched.
      if (bytes.length <= maxBytes) {
        return PreparedAttachment(
          name: file.name,
          contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
          bytes: bytes,
        );
      }
      final shrunk = await compute(_shrinkImage, bytes);
      if (shrunk == null) {
        throw AttachmentException(
          tr('This photo could not be resized to fit. Please try a different photo.'),
        );
      }
      final baseName = file.name.contains('.')
          ? file.name.substring(0, file.name.lastIndexOf('.'))
          : file.name;
      return PreparedAttachment(
        name: '$baseName.jpg',
        contentType: 'image/jpeg',
        bytes: shrunk,
        originalSize: bytes.length,
      );
    }

    throw AttachmentException(tr('Only PDF, JPG and PNG files can be attached.'));
  }

  /// Adds the attachment document to [batch] alongside the leave request, so
  /// both are saved together or not at all. Returns the attachment's id.
  static String addToBatch(
    WriteBatch batch,
    DocumentReference leaveRef,
    PreparedAttachment file,
  ) {
    final ref = leaveRef.collection('attachments').doc();
    batch.set(ref, {
      'name': file.name,
      'contentType': file.contentType,
      'size': file.bytes.length,
      'data': Blob(file.bytes),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// Loads an attachment for viewing.
  static Future<StoredAttachment> load(DocumentReference leaveRef, String attachmentId) async {
    final snap = await leaveRef.collection('attachments').doc(attachmentId).get();
    final data = snap.data();
    final blob = data?['data'];
    if (data == null || blob is! Blob) {
      throw AttachmentException(tr('This attachment could not be found.'));
    }
    return StoredAttachment(
      name: (data['name'] ?? tr('Attachment')).toString(),
      contentType: (data['contentType'] ?? '').toString(),
      bytes: blob.bytes,
    );
  }

  /// Deletes every attachment under a leave request (used before deleting it).
  static Future<void> deleteAll(DocumentReference leaveRef) async {
    final snap = await leaveRef.collection('attachments').get();
    for (final d in snap.docs) {
      await d.reference.delete();
    }
  }
}

/// Resizes to at most 2000px on the long side and lowers JPEG quality until
/// the result fits. Runs in a background isolate on mobile.
Uint8List? _shrinkImage(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return null;
  // Respect the camera's rotation flag so the photo isn't sideways.
  var image = img.bakeOrientation(decoded);

  for (final maxSide in [2000, 1600, 1280, 1024]) {
    final longest = image.width > image.height ? image.width : image.height;
    final resized = longest > maxSide
        ? img.copyResize(
            image,
            width: image.width >= image.height ? maxSide : null,
            height: image.height > image.width ? maxSide : null,
            interpolation: img.Interpolation.average,
          )
        : image;
    for (final quality in [85, 75, 65, 55]) {
      final out = img.encodeJpg(resized, quality: quality);
      if (out.length <= LeaveAttachments.maxBytes) return out;
    }
    image = resized;
  }
  return null;
}

class PreparedAttachment {
  const PreparedAttachment({
    required this.name,
    required this.contentType,
    required this.bytes,
    this.originalSize,
  });

  final String name;
  final String contentType;
  final Uint8List bytes;

  /// Set when the file was shrunk, so the UI can say "resized from 4.2 MB".
  final int? originalSize;

  bool get wasResized => originalSize != null;
}

class StoredAttachment {
  const StoredAttachment({required this.name, required this.contentType, required this.bytes});

  final String name;
  final String contentType;
  final Uint8List bytes;

  bool get isPdf => contentType == 'application/pdf' || name.toLowerCase().endsWith('.pdf');
}

class AttachmentException implements Exception {
  const AttachmentException(this.message);
  final String message;

  @override
  String toString() => message;
}
