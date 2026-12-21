import 'dart:async';
import 'dart:convert';

// Needed because flutter_quill 11.6.0's IconButtonData.style expects legacy
// package:flutter/material.dart ButtonStyle rather than package:material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm show IconButton;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';

class MyNotesCard extends StatefulWidget {
  const MyNotesCard({
    super.key,
    required this.initialDeltaJson,
    required this.initialPlainText,
    required this.lastEditedMs,
    required this.onSave,
  });

  final String? initialDeltaJson;
  final String? initialPlainText;
  final int? lastEditedMs;
  final Future<void> Function(String deltaJson, String plainText) onSave;

  @override
  State<MyNotesCard> createState() => _MyNotesCardState();
}

class _MyNotesCardState extends State<MyNotesCard> {
  static const Duration _autoSaveDelay = Duration(seconds: 2);
  static final DateFormat _timestampFormat = DateFormat('dd/MM/yyyy HH:mm');

  late final QuillController _controller;
  late final FocusNode _focusNode;
  late final ScrollController _scrollController;
  StreamSubscription<DocChange>? _changesSub;
  Timer? _debounceTimer;

  bool _isDirty = false;
  bool _isSaving = false;
  bool _pendingSaveAfterCurrent = false;
  String? _saveError;
  int? _lastSavedAtMs;

  @override
  void initState() {
    super.initState();
    _lastSavedAtMs = widget.lastEditedMs;
    _focusNode = FocusNode();
    _scrollController = ScrollController();

    final document = _buildInitialDocument(
      widget.initialDeltaJson,
      widget.initialPlainText,
    );
    _controller = QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _changesSub = _controller.document.changes.listen(_handleDocumentChange);
  }

  @override
  void didUpdateWidget(covariant MyNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingMs = widget.lastEditedMs;
    if (incomingMs != oldWidget.lastEditedMs &&
        incomingMs != null &&
        (_lastSavedAtMs == null || incomingMs > _lastSavedAtMs!)) {
      _lastSavedAtMs = incomingMs;
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _changesSub?.cancel();
    if (_isDirty) {
      final deltaJson = _serializeDelta();
      final plainText = _serializePlainText();
      unawaited(
        widget.onSave(deltaJson, plainText).catchError((Object error) {
          debugPrint('Failed to flush dirty notes on dispose: $error');
        }),
      );
    }
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  static Document _buildInitialDocument(String? deltaJson, String? plainText) {
    if (deltaJson != null && deltaJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(deltaJson);
        if (decoded is List && decoded.isNotEmpty) {
          return Document.fromJson(decoded);
        }
      } catch (_) {
        // Malformed JSON or invalid Delta structure degrades to plain text.
      }
    }
    final document = Document();
    if (plainText != null && plainText.isNotEmpty) {
      document.insert(0, plainText);
    }
    return document;
  }

  String _serializeDelta() {
    return jsonEncode(_controller.document.toDelta().toJson());
  }

  String _serializePlainText() {
    return _controller.document.toPlainText().trimRight();
  }

  void _handleDocumentChange(DocChange change) {
    _debounceTimer?.cancel();
    final shouldRebuild = !_isDirty || _saveError != null;
    _isDirty = true;
    _saveError = null;
    if (shouldRebuild && mounted) {
      setState(() {});
    }
    _debounceTimer = Timer(_autoSaveDelay, () {
      if (mounted) {
        unawaited(_saveNow());
      }
    });
  }

  Future<void> _saveNow() async {
    _debounceTimer?.cancel();
    if (_isSaving) {
      _pendingSaveAfterCurrent = true;
      return;
    }

    final deltaJson = _serializeDelta();
    final plainText = _serializePlainText();
    _isDirty = false;
    _pendingSaveAfterCurrent = false;
    if (mounted) {
      setState(() {
        _isSaving = true;
        _saveError = null;
      });
    } else {
      _isSaving = true;
    }

    try {
      await widget.onSave(deltaJson, plainText);
      _lastSavedAtMs = DateTime.now().millisecondsSinceEpoch;
    } catch (error) {
      _isDirty = true;
      _saveError = '$error';
    } finally {
      _isSaving = false;
      if (mounted) {
        setState(() {});
      }
      if (_pendingSaveAfterCurrent && mounted) {
        _pendingSaveAfterCurrent = false;
        unawaited(_saveNow());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;

    final String statusText;
    final Color statusColor;
    if (_isSaving) {
      statusText = l10n.notesSaving;
      statusColor = AppColors.textSecondary;
    } else if (_saveError != null) {
      statusText = _saveError!;
      statusColor = errorColor;
    } else if (_isDirty) {
      statusText = l10n.notesUnsaved;
      statusColor = AppColors.ratingStar;
    } else if (_lastSavedAtMs != null) {
      final formatted = _timestampFormat.format(
        DateTime.fromMillisecondsSinceEpoch(_lastSavedAtMs!),
      );
      statusText = l10n.notesLastEdited(formatted);
      statusColor = AppColors.textSecondary;
    } else {
      statusText = l10n.notesSaved;
      statusColor = AppColors.textSecondary;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.edit_note_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.notesTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.background.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  decoration: const BoxDecoration(
                    color: AppColors.elevatedSurface,
                    border: Border(
                      bottom: BorderSide(color: AppColors.border),
                    ),
                  ),
                  child: QuillSimpleToolbar(
                    controller: _controller,
                    config: QuillSimpleToolbarConfig(
                      multiRowsDisplay: false,
                      showDividers: false,
                      showFontFamily: false,
                      showFontSize: false,
                      showBoldButton: true,
                      showItalicButton: true,
                      showSmallButton: false,
                      showUnderLineButton: true,
                      showLineHeightButton: false,
                      showStrikeThrough: false,
                      showInlineCode: false,
                      showColorButton: false,
                      showBackgroundColorButton: false,
                      showClearFormat: false,
                      showAlignmentButtons: false,
                      showLeftAlignment: false,
                      showCenterAlignment: false,
                      showRightAlignment: false,
                      showJustifyAlignment: false,
                      showHeaderStyle: false,
                      showListNumbers: true,
                      showListBullets: true,
                      showListCheck: false,
                      showCodeBlock: false,
                      showQuote: false,
                      showIndent: false,
                      showLink: false,
                      showUndo: false,
                      showRedo: false,
                      showDirection: false,
                      showSearchButton: false,
                      showSubscript: false,
                      showSuperscript: false,
                      // ignore: experimental_member_use
                      showClipboardCut: false,
                      // ignore: experimental_member_use
                      showClipboardCopy: false,
                      // ignore: experimental_member_use
                      showClipboardPaste: false,
                      embedButtons: null,
                      customButtons: const <QuillToolbarCustomButtonOptions>[],
                      color: AppColors.elevatedSurface,
                      buttonOptions: QuillSimpleToolbarButtonOptions(
                        base: QuillToolbarBaseButtonOptions(
                          iconTheme: QuillIconTheme(
                            iconButtonSelectedData: IconButtonData(
                              color: AppColors.textPrimary,
                              style: fm.IconButton.styleFrom(
                                backgroundColor: AppColors.primary,
                              ),
                            ),
                            iconButtonUnselectedData: const IconButtonData(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: QuillEditor(
                    controller: _controller,
                    focusNode: _focusNode,
                    scrollController: _scrollController,
                    config: QuillEditorConfig(
                      scrollable: false,
                      autoFocus: false,
                      expands: false,
                      minHeight: 160,
                      placeholder: l10n.notesHint,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              key: const Key('notes_save_button'),
              onPressed: _isSaving ? null : _saveNow,
              icon: _isSaving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.textPrimary,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Text(l10n.notesSaveButton),
            ),
          ),
        ],
      ),
    );
  }
}
