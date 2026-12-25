import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

/// Builds a Quill [Document] from stored Delta JSON, falling back to plain text
/// if the JSON is missing, malformed, or not a non-empty Delta list.
Document buildQuillDocument(String? deltaJson, String? plainText) {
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

/// Serializes a Quill [Document] for SQLite persistence. Returns `null` for both
/// fields when the document contains only whitespace so empty notes clear DB columns.
({String? deltaJson, String? plainText}) serializeQuillDocument(
  Document document,
) {
  final plain = document.toPlainText().trimRight();
  if (plain.trim().isEmpty) {
    return (deltaJson: null, plainText: null);
  }
  return (
    deltaJson: jsonEncode(document.toDelta().toJson()),
    plainText: plain,
  );
}

/// Builds the selection/paste context menu using `package:material_ui` so
/// `QuillEditor` does not look up legacy `package:flutter/material`
/// `MaterialLocalizations` (which is absent under `material_ui`'s `MaterialApp`).
Widget buildQuillContextMenu(
  BuildContext context,
  QuillRawEditorState rawEditorState,
) {
  return TextFieldTapRegion(
    child: AdaptiveTextSelectionToolbar.buttonItems(
      buttonItems: rawEditorState.contextMenuButtonItems,
      anchors: rawEditorState.contextMenuAnchors,
    ),
  );
}
