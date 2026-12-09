import '../../core/human_error.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/file_readers.dart';
import '../../services/file_writers.dart';

/// Basic Excel editor: tap a cell to change its value, add rows,
/// then save back as a valid .xlsx. Honestly labelled basic —
/// formulas and styling may simplify on save.
class XlsxEditScreen extends StatefulWidget {
  final DocumentModel document;
  const XlsxEditScreen({super.key, required this.document});

  @override
  State<XlsxEditScreen> createState() => _XlsxEditScreenState();
}

class _XlsxEditScreenState extends State<XlsxEditScreen> {
  List<XlsxSheet>? _sheets;
  Object? _error;
  bool _saving = false;
  int _sheetIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.document.path).readAsBytes();
      if (mounted) setState(() => _sheets = xlsxSheets(bytes));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _editCell(int row, int col) async {
    final sheet = _sheets![_sheetIndex];
    final current = col < sheet.rows[row].length ? sheet.rows[row][col] : '';
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Cell ${String.fromCharCode(65 + col)}${row + 1}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Value'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, controller.text),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    if (value == null) return;
    setState(() {
      final rows = [
        for (final r in sheet.rows) [...r],
      ];
      while (rows[row].length <= col) {
        rows[row].add('');
      }
      rows[row][col] = value;
      _sheets![_sheetIndex] = XlsxSheet(name: sheet.name, rows: rows);
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final file = File(widget.document.path);
      final original = await file.readAsBytes();
      await file.writeAsBytes(rewriteXlsxSheets(original, _sheets!));
      if (!mounted) return;
      await context.read<AppProvider>().refreshDocument(widget.document);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved as .xlsx in place.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'Save failed. Please try again.'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheets = _sheets;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Edit ${widget.document.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: sheets == null || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.goldDark,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppTheme.obsidian,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Text(
              'Basic Excel editing: tap a cell to change its value. '
              'Formulas and styling may simplify on save.',
              style: TextStyle(
                color: AppTheme.champagne,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (sheets != null && sheets.length > 1)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                children: [
                  for (var i = 0; i < sheets.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(sheets[i].name),
                        selected: i == _sheetIndex,
                        onSelected: (_) => setState(() => _sheetIndex = i),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: sheets == null
                ? Center(
                    child: _error != null
                        ? Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              humanError(
                                _error!,
                                fallback: 'Could not open this spreadsheet for editing.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppTheme.mutedText),
                            ),
                          )
                        : const CircularProgressIndicator(),
                  )
                : _grid(sheets[_sheetIndex]),
          ),
          if (sheets != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      final sheet = sheets[_sheetIndex];
                      final width = sheet.rows.isEmpty
                          ? 3
                          : sheet.rows.first.length;
                      _sheets![_sheetIndex] = XlsxSheet(
                        name: sheet.name,
                        rows: [...sheet.rows, List<String>.filled(width, '')],
                      );
                    });
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add row'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _grid(XlsxSheet sheet) {
    final columns = sheet.rows.fold<int>(
      0,
      (max, r) => r.length > max ? r.length : max,
    );
    if (columns == 0) {
      return const Center(
        child: Text(
          'Empty sheet — add a row to start.',
          style: TextStyle(color: AppTheme.mutedText),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: AppTheme.border),
          children: [
            for (var r = 0; r < sheet.rows.length; r++)
              TableRow(
                children: [
                  for (var c = 0; c < columns; c++)
                    InkWell(
                      onTap: () => _editCell(r, c),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 74,
                          minHeight: 38,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        color: r == 0
                            ? AppTheme.chipBackground
                            : AppTheme.pureWhite,
                        child: Text(
                          c < sheet.rows[r].length ? sheet.rows[r][c] : '',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: r == 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
