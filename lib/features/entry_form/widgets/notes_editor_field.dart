// Needed because flutter_quill 11.6.0's IconButtonData.style expects legacy
// package:flutter/material.dart ButtonStyle rather than package:material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm show IconButton;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/notes_document_helper.dart';
import '../../../l10n/app_localizations.dart';

class NotesEditorField extends StatelessWidget {
  const NotesEditorField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.scrollController,
    required this.enabled,
  });

  final QuillController controller;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          IgnorePointer(
            ignoring: !enabled,
            child: Opacity(
              opacity: enabled ? 1.0 : 0.6,
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.elevatedSurface,
                  border: Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                ),
                child: QuillSimpleToolbar(
                  controller: controller,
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
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: QuillEditor(
              controller: controller,
              focusNode: focusNode,
              scrollController: scrollController,
              config: QuillEditorConfig(
                scrollable: false,
                autoFocus: false,
                expands: false,
                minHeight: 140,
                placeholder: l10n.notesHint,
                contextMenuBuilder: buildQuillContextMenu,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
