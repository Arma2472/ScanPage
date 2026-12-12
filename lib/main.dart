import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/document_scanner_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ScanPageApp());
}

class ScanPageApp extends StatelessWidget {
  const ScanPageApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3157D5);
    return MaterialApp(
      title: 'ScanPage',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF6F7FB),
          centerTitle: false,
        ),
      ),
      home: const ScannerHomePage(),
    );
  }
}

class ScannerHomePage extends StatefulWidget {
  const ScannerHomePage({super.key});

  @override
  State<ScannerHomePage> createState() => _ScannerHomePageState();
}

class _ScannerHomePageState extends State<ScannerHomePage> {
  final DocumentScannerService _service = DocumentScannerService();
  ScannedDocument? _document;
  bool _busy = false;
  String? _lastLocation;
  String? _error;
  int _pageLimit = 10;
  String _format = 'PDF';
  int _imageIndex = 0;

  Uint8List? get _currentBytes {
    final doc = _document;
    if (doc == null) return null;
    if (_format == 'PDF') return doc.pdfBytes;
    if (doc.images.isEmpty) return null;
    return doc.images[_imageIndex.clamp(0, doc.images.length - 1).toInt()];
  }

  String get _fileName =>
      _format == 'PDF' ? 'document_scan.pdf' : 'document_scan_page_${_imageIndex + 1}.jpg';

  String get _mimeType => _format == 'PDF' ? 'application/pdf' : 'image/jpeg';

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = _friendlyPlatformError(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Une erreur est survenue : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyPlatformError(PlatformException error) {
    final message = (error.message ?? '').toLowerCase();
    final code = error.code.toLowerCase();
    if (code.contains('cancel') || message.contains('cancel')) {
      return 'Opération annulée.';
    }
    if (message.contains('play services') ||
        message.contains('google play') ||
        code.contains('unavailable')) {
      return 'Google Play services est absent ou doit être mis à jour. '
          'Installez ses mises à jour puis réessayez.';
    }
    return 'Erreur Android (${error.code}) : ${error.message ?? 'détail indisponible'}';
  }

  Future<void> _scan() => _runBusy(() async {
        final result = await _service.scan(pageLimit: _pageLimit);
        if (!mounted) return;
        if (result == null) {
          setState(() => _error = 'Numérisation annulée ou aucun document obtenu.');
          return;
        }
        setState(() {
          _document = result;
          _imageIndex = 0;
          _format = result.hasPdf ? 'PDF' : 'IMAGE';
          _lastLocation = null;
        });
      });

  Future<void> _share() async {
    final bytes = _currentBytes;
    if (bytes == null) return;
    await _runBusy(() => _service.share(
          bytes: bytes,
          fileName: _fileName,
          mimeType: _mimeType,
        ));
  }

  Future<void> _save() async {
    final bytes = _currentBytes;
    if (bytes == null) return;
    await _runBusy(() async {
      final location = await _service.save(
        bytes: bytes,
        fileName: _fileName,
        mimeType: _mimeType,
      );
      if (!mounted) return;
      setState(() {
        _lastLocation = location ?? 'Enregistrement annulé';
      });
      if (location == null) {
        setState(() => _error = 'Enregistrement annulé.');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Document enregistré avec succès.')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final doc = _document;
    final hasCurrentFile = _currentBytes != null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.document_scanner_outlined, color: Color(0xFF3157D5)),
            SizedBox(width: 10),
            Text('ScanPage', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2949B8), Color(0xFF5276E8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.document_scanner, color: Colors.white, size: 34),
                  SizedBox(height: 18),
                  Text(
                    'Vos documents,\nnumérisés simplement.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      height: 1.15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Détection automatique, retouche et export PDF ou image.',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            _sectionTitle('Numérisation'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Nombre maximum de pages'),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      value: _pageLimit,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: [1, 5, 10, 20, 50]
                          .map((n) => DropdownMenuItem(value: n, child: Text('$n pages')))
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _pageLimit = value ?? 10),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scanner'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                    if (_busy) ...[
                      const SizedBox(height: 14),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      const Text('Traitement en cours…', style: TextStyle(color: Colors.grey)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle('Document obtenu'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: doc == null
                    ? const SizedBox(
                        height: 110,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.insert_drive_file_outlined, size: 34, color: Colors.grey),
                              SizedBox(height: 8),
                              Text('Aucun document pour le moment',
                                  style: TextStyle(color: Colors.grey)),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.check_circle, color: Colors.green),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${doc.pageCount} page(s) numérisée(s)',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SegmentedButton<String>(
                            segments: [
                              if (doc.hasPdf)
                                const ButtonSegment(value: 'PDF', label: Text('PDF'), icon: Icon(Icons.picture_as_pdf)),
                              if (doc.hasImages)
                                const ButtonSegment(value: 'IMAGE', label: Text('Images'), icon: Icon(Icons.image_outlined)),
                            ],
                            selected: {_format},
                            onSelectionChanged: (value) => setState(() {
                              _format = value.first;
                              _imageIndex = 0;
                            }),
                          ),
                          if (_format == 'IMAGE' && doc.images.length > 1) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Text('Page :'),
                                const SizedBox(width: 12),
                                DropdownButton<int>(
                                  value: _imageIndex,
                                  items: List.generate(
                                    doc.images.length,
                                    (i) => DropdownMenuItem(value: i, child: Text('${i + 1} / ${doc.images.length}')),
                                  ),
                                  onChanged: (value) => setState(() => _imageIndex = value ?? 0),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F2F8),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(_format == 'PDF' ? Icons.picture_as_pdf : Icons.image,
                                    color: const Color(0xFF3157D5)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(_fileName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ),
                          ),
                          if (_lastLocation != null) ...[
                            const SizedBox(height: 10),
                            SelectableText('Emplacement : $_lastLocation',
                                style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          ],
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle('Exporter'),
            FilledButton.tonalIcon(
              onPressed: (!hasCurrentFile || _busy) ? null : _share,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Partager'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: (!hasCurrentFile || _busy) ? null : _save,
              icon: const Icon(Icons.save_alt),
              label: const Text('Enregistrer sur l’appareil'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEEEE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: const TextStyle(color: Colors.red))),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _error = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const Center(
              child: Text('ScanPage • Numérisation sur votre appareil',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      );
}
