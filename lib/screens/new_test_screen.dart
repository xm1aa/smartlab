import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/test_provider.dart';
import '../services/api_service.dart';
import '../widgets/ui.dart';
import '../models/upload_limits.dart';
import '../widgets/test_value_input.dart';
import '../widgets/report_upload.dart';

// A file the user picked, kept in memory until we send it
class _PickedFile {
  final String name;
  final Uint8List bytes;

  _PickedFile(this.name, this.bytes);

  bool get isImage {
    final lower = name.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg');
  }
}

// Page where the user adds a new test (upload report and/or type values)
class NewTestScreen extends StatefulWidget {
  const NewTestScreen({super.key});

  @override
  State<NewTestScreen> createState() => _NewTestScreenState();
}

class _NewTestScreenState extends State<NewTestScreen> {
  // Quick buttons to fill the test name
  static const _commonTests = [
    'Complete Blood Count',
    'Lipid Panel',
    'Thyroid Function',
    'Blood Glucose',
    'Liver Function',
    'Kidney Function',
  ];

  final _testNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final List<_PickedFile> _files = [];
  // start with one empty row for typed values
  final List<TestValueInputController> _values = [TestValueInputController()];
  bool _isSubmitting = false;
  bool _isPicking = false;

  @override
  void dispose() {
    _testNameController.dispose();
    _descriptionController.dispose();
    for (final v in _values) {
      v.dispose();
    }
    super.dispose();
  }

  // Open the file picker and add the chosen files after checking them
  Future<void> _pickFiles() async {
    if (_isPicking || _isSubmitting) return;
    setState(() => _isPicking = true);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: UploadLimits.extensions,
      );
      final added = <_PickedFile>[];
      for (final file in picked) {
        if (!mounted) return;
        // skip files that are already added
        if (_files.any((f) => f.name == file.name) ||
            added.any((f) => f.name == file.name)) {
          continue;
        }
        final size = await file.length();
        if (!mounted) return;
        // first check the size before reading the file
        final error = UploadLimits.validate(
            file.name, size ?? 1, _files.length + added.length);
        if (error != null) {
          _toast(error);
          continue;
        }
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        // check again with the real size after reading it
        final actualError = UploadLimits.validate(
            file.name, bytes.length, _files.length + added.length);
        if (actualError != null) {
          _toast(actualError);
          continue;
        }
        added.add(_PickedFile(file.name, bytes));
      }
      if (mounted && added.isNotEmpty) setState(() => _files.addAll(added));
    } catch (_) {
      if (mounted) _toast('Could not read that file. Please choose it again.');
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  // Small popup message at the bottom
  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // Validate the inputs, send everything to the AI, then open the results
  Future<void> _analyze() async {
    if (_isSubmitting || _isPicking) return;
    if (_values.any((row) => row.isPartlyFilled)) {
      _toast('Enter both a name and value, or clear the incomplete row.');
      return;
    }
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) return;

    // only the rows that are filled
    final typedValues = [
      for (final v in _values.where((v) => v.isFilled))
        TypedValue(
            name: v.name.text.trim(),
            value: v.value.text.trim(),
            unit: v.unit.text.trim()),
    ];
    if (_files.isEmpty && typedValues.isEmpty) {
      _toast('Upload your report or enter at least one test value');
      return;
    }
    // stop if the user has no analyses left
    if (user.remainingAnalyses <= 0) {
      _toast('You have used all your analyses.');
      return;
    }

    setState(() => _isSubmitting = true);
    final tests = context.read<TestProvider>();
    final name = _testNameController.text.trim();

    final entryId = await tests.analyzeAndSave(
      userId: user.id,
      testName: name.isEmpty ? 'Lab Test' : name,
      description: _descriptionController.text.trim(),
      files: [for (final f in _files) AnalysisFile(f.name, f.bytes)],
      typedValues: typedValues,
    );

    // count this analysis for the user
    if (entryId != null && auth.currentUser?.id == user.id) {
      try {
        await auth.recordAnalysisUsed();
      } catch (e) {
        debugPrint('Could not record analysis usage: $e');
      }
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (auth.currentUser?.id != user.id) return;
    // go to the results page of the new test
    if (entryId != null) {
      context.go('/home/results/$entryId');
    } else {
      _toast(tests.error ?? 'Analysis failed');
    }
  }

  // Show the file size as B / KB / MB
  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      body: Column(
        children: [
          const PageHeader(title: 'New Test Entry'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const FieldLabel('Test Name'),
                TextField(
                  controller: _testNameController,
                  decoration: const InputDecoration(
                    hintText: 'e.g., Complete Blood Count',
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                // Common test name chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final test in _commonTests)
                      InkWell(
                        onTap: () =>
                            setState(() => _testNameController.text = test),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                              color: Tw.blue50,
                              borderRadius: BorderRadius.circular(999)),
                          child: Text(test,
                              style: const TextStyle(
                                  fontSize: 14, color: Tw.blue700)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                const FieldLabel('Description', trailing: OptionalTag()),
                TextField(
                  controller: _descriptionController,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    hintText:
                        'Add any notes or context about this test (symptoms, concerns, etc.)',
                    fillColor: Colors.white,
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(bottom: 40),
                      child: Icon(Icons.notes, size: 16),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const FieldLabel('Upload Files', trailing: OptionalTag()),
                // Upload box
                ReportUploadBox(
                  onTap: _isSubmitting || _isPicking ? null : _pickFiles,
                  child: const Column(
                    children: [
                      IconBox(
                          icon: Icons.upload_outlined,
                          background: Tw.blue100,
                          color: Tw.blue600,
                          size: 24),
                      SizedBox(height: 12),
                      Text('Tap to upload your report',
                          style: TextStyle(fontSize: 14, color: Tw.gray900)),
                      SizedBox(height: 4),
                      Text('JPG, PNG or PDF · Up to 5 files, 20 MB each',
                          style: TextStyle(fontSize: 12, color: Tw.muted)),
                    ],
                  ),
                ),
                // List of the picked files with a preview and a remove button
                for (final file in _files) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Tw.gray200),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: file.isImage
                              ? Image.memory(file.bytes,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.broken_image_outlined))
                              : Container(
                                  width: 48,
                                  height: 48,
                                  color: Tw.indigo50,
                                  child: const Icon(Icons.description_outlined,
                                      color: Tw.indigo500),
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(file.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14)),
                              Text(_formatSize(file.bytes.length),
                                  style: const TextStyle(
                                      fontSize: 12, color: Tw.muted)),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: _isSubmitting
                              ? null
                              : () => setState(() => _files.remove(file)),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                                color: Tw.gray100, shape: BoxShape.circle),
                            child: const Icon(Icons.close,
                                size: 16, color: Tw.gray500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(
                        child: Text('Test Values',
                            style: TextStyle(fontSize: 16, color: Tw.gray900))),
                    TextButton.icon(
                      onPressed: _isSubmitting || _values.length >= 100
                          ? null
                          : () => setState(
                              () => _values.add(TestValueInputController())),
                      icon: const Icon(Icons.add, size: 16, color: Tw.blue600),
                      label: const Text('Add Value',
                          style: TextStyle(fontSize: 14, color: Tw.blue600)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                // One card for each typed value
                for (var i = 0; i < _values.length; i++) ...[
                  TestValueCard(
                    index: i,
                    row: _values[i],
                    onRemove: !_isSubmitting && _values.length > 1
                        ? () => setState(() => _values.removeAt(i).dispose())
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 4),
                // Analyze button
                BigButton(
                  label: _isSubmitting
                      ? 'Analyzing… this can take a minute'
                      : 'Analyze with AI',
                  icon: Icons.auto_awesome,
                  gradient: AppTheme.actionGradient,
                  loading: _isSubmitting,
                  onPressed: _isPicking ? null : _analyze,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Our AI will provide detailed analysis and explanations of your results',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Tw.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
