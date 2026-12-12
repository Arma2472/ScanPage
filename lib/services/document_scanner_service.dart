import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:share_plus/share_plus.dart';

/// Résultat local d'une session de numérisation.
class ScannedDocument {
  const ScannedDocument({
    required this.pdfBytes,
    required this.images,
    required this.pageCount,
  });

  final Uint8List? pdfBytes;
  final List<Uint8List> images;
  final int pageCount;

  bool get hasPdf => pdfBytes != null && pdfBytes!.isNotEmpty;
  bool get hasImages => images.isNotEmpty;
}

/// Centralise les appels aux plugins et les accès aux fichiers.
class DocumentScannerService {
  static const MethodChannel _androidSaveChannel =
      MethodChannel('com.uixdev.scanpage/save_document');

  /// Lance l'interface Google ML Kit. Le scanner gère lui-même la caméra,
  /// la détection des bords, le recadrage et les filtres.
  Future<ScannedDocument?> scan({int pageLimit = 10}) async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {
          DocumentFormat.pdf,
          DocumentFormat.jpeg,
        },
        mode: ScannerMode.full,
        pageLimit: pageLimit,
        isGalleryImport: true,
      ),
    );

    try {
      final result = await scanner.scanDocument();
      if (result == null) return null;

      Uint8List? pdfBytes;
      final pdfPath = result.pdf?.uri;
      if (pdfPath != null && pdfPath.isNotEmpty) {
        pdfBytes = await File(pdfPath).readAsBytes();
      }

      final images = <Uint8List>[];
      for (final imagePath in result.images ?? <String>[]) {
        images.add(await File(imagePath).readAsBytes());
      }

      if (pdfBytes == null && images.isEmpty) return null;

      return ScannedDocument(
        pdfBytes: pdfBytes,
        images: images,
        pageCount: result.pdf?.pageCount ?? images.length,
      );
    } finally {
      await scanner.close();
    }
  }

  /// Ouvre le sélecteur système Android de partage (Quick Share, Bluetooth…).
  Future<void> share({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final file = XFile.fromData(
      bytes,
      name: fileName,
      mimeType: mimeType,
    );
    await Share.shareXFiles(
      [file],
      subject: fileName,
      text: 'Document numérisé avec ScanPage',
    );
  }

  /// Tente d'abord file_picker.saveFile, puis utilise le sélecteur SAF Android
  /// si cette fonction n'est pas prise en charge par la plateforme Android.
  Future<String?> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer le document',
        fileName: fileName,
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: [fileName.split('.').last],
      );
      if (path != null && path.isNotEmpty) return path;
    } on UnsupportedError {
      // Android : repli vers le sélecteur Storage Access Framework.
    } on MissingPluginException {
      // Le canal natif assure le même repli si le plugin ne propose pas saveFile.
    }

    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'La sauvegarde par sélecteur n’est pas disponible sur cette plateforme.',
      );
    }

    final uri = await _androidSaveChannel.invokeMethod<String>(
      'saveDocument',
      {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
      },
    );
    return uri;
  }
}
