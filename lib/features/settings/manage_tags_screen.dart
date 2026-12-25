import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/models/tag.dart';
import '../../l10n/app_localizations.dart';
import '../home/home_providers.dart';

class ManageTagsScreen extends ConsumerWidget {
  const ManageTagsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final tagsAsync = ref.watch(allTagsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        automaticallyImplyLeading: !embedded,
        title: Text(
          embedded ? l10n.navTags : l10n.settingsManageTags,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              tooltip: l10n.entryAddTag,
              icon: Icon(Icons.add_rounded, color: colors.textPrimary),
              onPressed: tagsAsync.isLoading || tagsAsync.hasError
                  ? null
                  : () {
                      final existingTags = tagsAsync.value ?? const <Tag>[];
                      _showTagNameDialog(context, existingTags: existingTags);
                    },
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: tagsAsync.when(
          loading: () => Center(
            child: CircularProgressIndicator(color: colors.primary),
          ),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(allTagsProvider),
                    child: Text(l10n.actionRetry),
                  ),
                ],
              ),
            ),
          ),
          data: (tags) {
            if (tags.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.manageTagsEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 8, 16, embedded ? 44 : 24),
              itemCount: tags.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final tag = tags[index];
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.label_outline_rounded,
                        size: 20,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                tag.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            if (tag.isDefault) ...<Widget>[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.elevatedSurface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Text(
                                  l10n.manageTagsDefaultBadge,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey<String>('rename-tag-${tag.name}'),
                        tooltip: l10n.actionEdit,
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 20,
                          color: colors.textSecondary,
                        ),
                        onPressed: () => _showTagNameDialog(
                          context,
                          existingTags: tags,
                          editingTag: tag,
                        ),
                      ),
                      IconButton(
                        key: ValueKey<String>('delete-tag-${tag.name}'),
                        tooltip: l10n.actionDelete,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: colors.textSecondary,
                        ),
                        onPressed: () =>
                            _confirmDeleteTag(context, ref, l10n, tag),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _showTagNameDialog(
    BuildContext context, {
    required List<Tag> existingTags,
    Tag? editingTag,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _TagNameDialog(
        existingTags: existingTags,
        editingTag: editingTag,
      ),
    );
  }

  Future<void> _confirmDeleteTag(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Tag tag,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.manageTagsDeleteTitle),
        content: Text(l10n.manageTagsDeleteBody(tag.name)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.actionCancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.actionDelete),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    final container = ProviderScope.containerOf(context, listen: false);
    final repo = container.read(tagRepositoryProvider);
    try {
      await repo.deleteTag(tag.id);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.manageTagsDeleteError)));
      }
      return;
    }

    try {
      if (container.read(entryFilterProvider).tagId == tag.id) {
        container.read(entryFilterProvider.notifier).clearTag();
      }
    } on StateError {
      // ProviderScope may already be disposed in teardown.
    }
    recordLocalDataMutation(container);
  }
}

class _TagNameDialog extends ConsumerStatefulWidget {
  const _TagNameDialog({
    required this.existingTags,
    this.editingTag,
  });

  final List<Tag> existingTags;
  final Tag? editingTag;

  @override
  ConsumerState<_TagNameDialog> createState() => _TagNameDialogState();
}

class _TagNameDialogState extends ConsumerState<_TagNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.editingTag?.name ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = l10n.manageTagsEmptyError);
      return;
    }

    final lower = trimmed.toLowerCase();
    final hasDuplicate = widget.existingTags.any(
      (tag) =>
          tag.id != widget.editingTag?.id && tag.name.toLowerCase() == lower,
    );
    if (hasDuplicate) {
      setState(() => _errorText = l10n.manageTagsDuplicateError);
      return;
    }

    setState(() {
      _errorText = null;
      _saving = true;
    });

    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final repo = container.read(tagRepositoryProvider);
      if (widget.editingTag == null) {
        final latestTags = await repo.getAllTags();
        final existsInDb = latestTags.any(
          (tag) => tag.name.toLowerCase() == lower,
        );
        if (existsInDb) {
          if (mounted) {
            setState(() {
              _errorText = l10n.manageTagsDuplicateError;
              _saving = false;
            });
          }
          return;
        }
        await repo.getOrCreateTag(trimmed);
      } else {
        await repo.renameTag(widget.editingTag!.id, trimmed);
      }
      recordLocalDataMutation(container);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on DatabaseException catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.isUniqueConstraintError()
              ? l10n.manageTagsDuplicateError
              : l10n.manageTagsSaveError;
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.manageTagsSaveError;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.editingTag != null;

    return AlertDialog(
      title: Text(isEditing ? l10n.manageTagsRenameTitle : l10n.entryAddTag),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          hintText: l10n.entryTagNameHint,
          errorText: _errorText,
        ),
        onChanged: (_) {
          if (_errorText != null) {
            setState(() => _errorText = null);
          }
        },
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
