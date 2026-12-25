import 'package:flutter_quill/flutter_quill.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/notes_document_helper.dart';
import '../../../l10n/app_localizations.dart';

class MyNotesCard extends StatefulWidget {
  const MyNotesCard({
    super.key,
    required this.initialDeltaJson,
    required this.initialPlainText,
    required this.lastEditedMs,
    required this.onEdit,
  });

  final String? initialDeltaJson;
  final String? initialPlainText;
  final int? lastEditedMs;
  final VoidCallback onEdit;

  @override
  State<MyNotesCard> createState() => _MyNotesCardState();
}

class _MyNotesCardState extends State<MyNotesCard> {
  static final DateFormat _timestampFormat = DateFormat('dd/MM/yyyy HH:mm');

  late QuillController _controller;
  late final FocusNode _focusNode;
  late final ScrollController _scrollController;
  late bool _isEmpty;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(canRequestFocus: false);
    _scrollController = ScrollController();
    _controller = _createReadOnlyController();
  }

  QuillController _createReadOnlyController() {
    final document = buildQuillDocument(
      widget.initialDeltaJson,
      widget.initialPlainText,
    );
    _isEmpty = document.toPlainText().trim().isEmpty;
    return QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
      readOnly: true,
    );
  }

  @override
  void didUpdateWidget(covariant MyNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDeltaJson != oldWidget.initialDeltaJson ||
        widget.initialPlainText != oldWidget.initialPlainText) {
      final previousController = _controller;
      _controller = _createReadOnlyController();
      // Defer disposal until after QuillRawEditor detaches in this build pass.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousController.dispose();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final editedMs = widget.lastEditedMs;
    final formattedTimestamp = editedMs == null
        ? null
        : _timestampFormat.format(DateTime.fromMillisecondsSinceEpoch(editedMs));

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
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
              Flexible(
                fit: FlexFit.loose,
                child: Text(
                  l10n.notesTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: (_isEmpty || formattedTimestamp == null)
                    ? const SizedBox.shrink()
                    : Text(
                        l10n.notesLastEdited(formattedTimestamp),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
              ),
              IconButton(
                key: const Key('notes_edit_button'),
                tooltip: l10n.actionEdit,
                onPressed: widget.onEdit,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 6, 8, 0),
            child: _isEmpty
                ? Text(
                    l10n.notesEmpty,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textSecondary,
                    ),
                  )
                : QuillEditor(
                    controller: _controller,
                    focusNode: _focusNode,
                    scrollController: _scrollController,
                    config: const QuillEditorConfig(
                      scrollable: false,
                      autoFocus: false,
                      expands: false,
                      showCursor: false,
                      enableInteractiveSelection: true,
                      padding: EdgeInsets.zero,
                      contextMenuBuilder: buildQuillContextMenu,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
