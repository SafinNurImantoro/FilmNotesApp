import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_image_cache.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/notes_document_helper.dart';
import '../../data/db/models/media_entry.dart';
import '../../data/storage/poster_storage_service.dart';
import '../../data/tmdb/tmdb_models.dart';
import '../../l10n/app_localizations.dart';
import '../detail/widgets/rating_picker_sheet.dart';
import 'widgets/notes_editor_field.dart';

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({
    super.key,
    this.existingEntry,
    this.prefillTmdb,
    this.pickPosterBytes,
    this.now,
  });

  final MediaEntry? existingEntry;
  final TmdbDetails? prefillTmdb;
  final Future<Uint8List?> Function()? pickPosterBytes;
  final DateTime Function()? now;

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen>
    with WidgetsBindingObserver {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey _notesSectionKey = GlobalKey();
  final ScrollController _formScrollController = ScrollController();

  late final TextEditingController _titleController;
  late final TextEditingController _yearController;
  late final TextEditingController _runtimeController;
  late final TextEditingController _synopsisController;
  late final TextEditingController _newTagController;
  late final QuillController _notesController;
  late final FocusNode _notesFocusNode;
  late final ScrollController _notesScrollController;
  late final String? _initialNotesDeltaJson;
  late final String? _initialNotesPlainText;
  double _lastBottomInset = 0;
  int _lastNotesLength = 0;

  late MediaType _mediaType;
  late WatchStatus _watchStatus;
  double? _userRating;
  DateTime? _watchedDate;

  Uint8List? _pickedPosterBytes;
  bool _posterRemoved = false;

  /// Canonical lowercase tag key -> display name.
  final Map<String, String> _availableTags = <String, String>{};
  final Set<String> _selectedTagKeys = <String>{};

  bool _isSaving = false;

  bool get _isEdit => widget.existingEntry != null;
  bool get _isTmdbLinked =>
      _isEdit ? widget.existingEntry!.tmdbId != null : widget.prefillTmdb != null;

  @override
  void initState() {
    super.initState();

    final existing = widget.existingEntry;
    final prefill = widget.prefillTmdb;

    if (existing != null) {
      _titleController = TextEditingController(text: existing.title);
      _yearController = TextEditingController(
        text: existing.releaseYear?.toString() ?? '',
      );
      _runtimeController = TextEditingController(
        text: existing.runtimeMinutes?.toString() ?? '',
      );
      _synopsisController = TextEditingController(text: existing.synopsis ?? '');
      _mediaType = existing.mediaType;
      _watchStatus = existing.watchStatus;
      _userRating = existing.userRating;
      _watchedDate = _parseIsoDate(existing.watchedDate);
      for (final tag in existing.tags) {
        _registerTag(tag.name, select: true);
      }
    } else if (prefill != null) {
      _titleController = TextEditingController(text: prefill.title);
      _yearController = TextEditingController(
        text: prefill.releaseYear?.toString() ?? '',
      );
      _runtimeController = TextEditingController(
        text: prefill.runtimeMinutes?.toString() ?? '',
      );
      _synopsisController = TextEditingController(text: prefill.synopsis ?? '');
      _mediaType = prefill.mediaType;
      _watchStatus = prefill.isUpcomingRelease(now: widget.now?.call())
          ? WatchStatus.upcoming
          : WatchStatus.watched;
      _userRating = null;
      _watchedDate = null;
      for (final tagName in prefill.canonicalTags) {
        _registerTag(tagName, select: true);
      }
    } else {
      _titleController = TextEditingController();
      _yearController = TextEditingController();
      _runtimeController = TextEditingController();
      _synopsisController = TextEditingController();
      _mediaType = MediaType.movie;
      _watchStatus = WatchStatus.watched;
      _userRating = null;
      _watchedDate = null;
    }

    _newTagController = TextEditingController();
    _notesFocusNode = FocusNode();
    _notesScrollController = ScrollController();
    _notesController = QuillController(
      document: buildQuillDocument(
        existing?.notesDeltaJson,
        existing?.notesPlainText,
      ),
      selection: const TextSelection.collapsed(offset: 0),
      config: const QuillControllerConfig(
        // Prevent Android Notes HTML / malformed clipboard crashes (e.g.
        // HTML_TEXT_NULL, unsupported CSS colors/units, or unexpected embeds).
        // ignore: experimental_member_use
        clipboardConfig: QuillClipboardConfig(
          // ignore: experimental_member_use
          enableExternalRichPaste: false,
        ),
      ),
    );
    final initialNotes = serializeQuillDocument(_notesController.document);
    _initialNotesDeltaJson = initialNotes.deltaJson;
    _initialNotesPlainText = initialNotes.plainText;
    _lastNotesLength = _notesController.document.length;
    WidgetsBinding.instance.addObserver(this);
    _notesFocusNode.addListener(_onNotesFocusChanged);
    _notesController.addListener(_onNotesChanged);
    _loadExistingTags();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notesFocusNode.removeListener(_onNotesFocusChanged);
    _notesController.removeListener(_onNotesChanged);
    _formScrollController.dispose();
    _titleController.dispose();
    _yearController.dispose();
    _runtimeController.dispose();
    _synopsisController.dispose();
    _newTagController.dispose();
    _notesController.dispose();
    _notesFocusNode.dispose();
    _notesScrollController.dispose();
    super.dispose();
  }

  void _onNotesFocusChanged() {
    if (_notesFocusNode.hasFocus) {
      _scrollNotesAboveKeyboard();
    }
  }

  void _onNotesChanged() {
    final currentLength = _notesController.document.length;
    final grew = currentLength > _lastNotesLength;
    _lastNotesLength = currentLength;
    if (grew && _notesFocusNode.hasFocus) {
      _scrollNotesAboveKeyboard();
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) {
      return;
    }
    final view = View.of(context);
    final bottomInset = view.viewInsets.bottom / view.devicePixelRatio;
    final keyboardGrowing = bottomInset > _lastBottomInset;
    _lastBottomInset = bottomInset;
    if (keyboardGrowing && _notesFocusNode.hasFocus) {
      _scrollNotesAboveKeyboard();
    }
  }

  void _scrollNotesAboveKeyboard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_notesFocusNode.hasFocus) {
        return;
      }
      final notesContext = _notesSectionKey.currentContext;
      if (notesContext == null) {
        return;
      }
      final box = notesContext.findRenderObject() as RenderBox?;
      final viewportHeight = _formScrollController.hasClients
          ? _formScrollController.position.viewportDimension
          : 0.0;
      final fitsInViewport =
          box != null && viewportHeight > 0 && box.size.height <= viewportHeight;
      Scrollable.ensureVisible(
        notesContext,
        alignment: fitsInViewport ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _loadExistingTags() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final tagRepo = container.read(tagRepositoryProvider);
    try {
      final tags = await tagRepo.getAllTags();
      if (!mounted) {
        return;
      }
      setState(() {
        for (final tag in tags) {
          final key = tag.name.trim().toLowerCase();
          if (key.isEmpty) continue;
          // Prefer existing DB casing when merging.
          _availableTags[key] = tag.name;
        }
      });
    } catch (_) {
      // Non-fatal: user can still type new tags or keep prefilled tags.
    }
  }

  void _registerTag(String rawName, {bool select = false}) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return;
    final key = trimmed.toLowerCase();
    _availableTags.putIfAbsent(key, () => trimmed);
    if (select) {
      _selectedTagKeys.add(key);
    }
  }

  void _addInlineTag() {
    final raw = _newTagController.text.trim();
    if (raw.isEmpty) {
      return;
    }
    setState(() {
      _registerTag(raw, select: true);
      _newTagController.clear();
    });
  }

  Future<void> _pickPoster() async {
    try {
      final Uint8List? bytes;
      if (widget.pickPosterBytes != null) {
        bytes = await widget.pickPosterBytes!();
      } else {
        final picker = ImagePicker();
        final file = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 2400,
          imageQuality: 90,
        );
        bytes = file == null ? null : await file.readAsBytes();
      }
      if (bytes == null || bytes.isEmpty || !mounted) {
        return;
      }
      setState(() {
        _pickedPosterBytes = bytes;
        _posterRemoved = false;
      });
    } catch (error) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  void _removePoster() {
    setState(() {
      _pickedPosterBytes = null;
      _posterRemoved = true;
    });
  }

  Future<void> _pickRating() async {
    final result = await RatingPickerSheet.show(
      context,
      initialRating: _userRating,
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      _userRating = result.value;
    });
  }

  Future<void> _pickWatchedDate() async {
    final now = DateTime.now();
    final initial = _watchedDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1888, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _watchedDate = picked;
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final mediaRepo = container.read(mediaRepositoryProvider);
    final tagRepo = container.read(tagRepositoryProvider);
    final posterStorage = container.read(posterStorageServiceProvider);
    final tmdbService = container.read(tmdbServiceProvider);

    final existing = widget.existingEntry;
    final prefill = widget.prefillTmdb;

    // Snapshot form state before any async gap so in-flight edits cannot
    // corrupt or blank out the submitted entry.
    FocusManager.instance.primaryFocus?.unfocus();
    final snapTitle = _titleController.text.trim();
    final snapYear = _parseOptionalInt(_yearController.text);
    final snapRuntime = _parseOptionalInt(_runtimeController.text);
    final snapSynopsis = _synopsisController.text.trim();
    final snapNotes = serializeQuillDocument(_notesController.document);
    final snapNotesChanged =
        snapNotes.deltaJson != _initialNotesDeltaJson ||
        snapNotes.plainText != _initialNotesPlainText;
    final snapMediaType = _mediaType;
    final snapWatchStatus = _watchStatus;
    final snapUserRating = _userRating;
    final snapWatchedDateIso = _watchedDate == null
        ? null
        : _formatIsoDate(_watchedDate!);
    final snapPickedPosterBytes = _pickedPosterBytes;
    final snapPosterRemoved = _posterRemoved;
    final snapSelectedTagNames = <String>[
      for (final key in _selectedTagKeys)
        if (_availableTags[key] != null &&
            _availableTags[key]!.trim().isNotEmpty)
          _availableTags[key]!,
    ];

    setState(() {
      _isSaving = true;
      _notesController.readOnly = true;
    });

    try {
      if (!_isEdit && prefill != null) {
        final duplicate = await mediaRepo.findByTmdb(
          prefill.tmdbId,
          prefill.mediaType,
        );
        if (duplicate != null) {
          messenger?.hideCurrentSnackBar();
          messenger?.showSnackBar(
            SnackBar(content: Text(l10n.entryDuplicateExists)),
          );
          if (mounted) {
            setState(() {
              _isSaving = false;
              _notesController.readOnly = false;
            });
          }
          return;
        }
      } else if (_isEdit && existing!.tmdbId != null) {
        final duplicate = await mediaRepo.findByTmdb(
          existing.tmdbId!,
          snapMediaType,
        );
        if (duplicate != null && duplicate.id != existing.id) {
          messenger?.hideCurrentSnackBar();
          messenger?.showSnackBar(
            SnackBar(content: Text(l10n.entryDuplicateExists)),
          );
          if (mounted) {
            setState(() {
              _isSaving = false;
              _notesController.readOnly = false;
            });
          }
          return;
        }
      }

      final entryId = _isEdit ? existing!.id : const Uuid().v4();
      final oldPosterPath = existing?.posterPath;
      String? posterPath = _isEdit ? existing!.posterPath : null;
      String? backdropPath = _isEdit ? existing!.backdropPath : null;
      var galleryPosterFailed = false;
      var tmdbImageDownloadFailed = false;
      final reservedFilenames = <String>[];
      void reserve(String filename) {
        posterStorage.reserveFilename(filename);
        reservedFilenames.add(filename);
      }

      final MediaEntry saved;
      final String? finalPosterPath;
      try {
        final imageTasks = <Future<void>>[];

        if (snapPickedPosterBytes != null) {
          reserve('${entryId}_poster.jpg');
          imageTasks.add(() async {
            try {
              posterPath = await posterStorage.savePosterBytes(
                entryId,
                snapPickedPosterBytes,
              );
            } catch (_) {
              galleryPosterFailed = true;
            }
          }());
        } else if (snapPosterRemoved) {
          posterPath = null;
        } else if (!_isEdit && prefill?.posterUrl != null) {
          final posterUrl = prefill!.posterUrl!;
          imageTasks.add(() async {
            final bytes = await tmdbService.downloadImage(posterUrl);
            if (bytes == null) {
              tmdbImageDownloadFailed = true;
              posterPath = null;
            } else {
              reserve('${entryId}_poster.jpg');
              try {
                posterPath = await posterStorage.savePosterBytes(
                  entryId,
                  bytes,
                );
              } catch (_) {
                tmdbImageDownloadFailed = true;
                posterPath = null;
              }
            }
          }());
        }

        if (!_isEdit && prefill?.backdropUrl != null) {
          final backdropUrl = prefill!.backdropUrl!;
          imageTasks.add(() async {
            final bytes = await tmdbService.downloadImage(backdropUrl);
            if (bytes == null) {
              tmdbImageDownloadFailed = true;
              backdropPath = null;
            } else {
              reserve('${entryId}_backdrop.jpg');
              try {
                backdropPath = await posterStorage.saveBackdropBytes(
                  entryId,
                  bytes,
                );
              } catch (_) {
                tmdbImageDownloadFailed = true;
                backdropPath = null;
              }
            }
          }());
        }

        if (imageTasks.isNotEmpty) {
          await Future.wait(imageTasks);
        }

        final tagIds = <int>[];
        for (final displayName in snapSelectedTagNames) {
          final tag = await tagRepo.getOrCreateTag(displayName);
          tagIds.add(tag.id);
        }

        final nowMs = DateTime.now().millisecondsSinceEpoch;

        MediaEntry? latest;
        if (_isEdit) {
          latest = await mediaRepo.getById(existing!.id);
          if (latest == null) {
            messenger?.hideCurrentSnackBar();
            messenger?.showSnackBar(
              SnackBar(content: Text(l10n.homeEmptyTitle)),
            );
            if (mounted) {
              setState(() {
                _isSaving = false;
                _notesController.readOnly = false;
              });
              Navigator.of(context).pop(null);
            }
            return;
          }
        }

        finalPosterPath =
            _isEdit && snapPickedPosterBytes == null && !snapPosterRemoved
            ? latest!.posterPath
            : posterPath;

        final entry = MediaEntry(
          id: entryId,
          tmdbId: _isEdit ? latest!.tmdbId : prefill?.tmdbId,
          mediaType: snapMediaType,
          title: snapTitle,
          originalTitle: _isEdit
              ? latest!.originalTitle
              : prefill?.originalTitle,
          releaseYear: snapYear,
          runtimeMinutes: snapRuntime,
          synopsis: snapSynopsis.isEmpty ? null : snapSynopsis,
          posterPath: finalPosterPath,
          backdropPath: _isEdit ? latest!.backdropPath : backdropPath,
          tmdbRating: _isEdit ? latest!.tmdbRating : prefill?.tmdbRating,
          userRating: snapUserRating,
          watchStatus: snapWatchStatus,
          isFavorite: _isEdit ? latest!.isFavorite : false,
          watchedDate: snapWatchedDateIso,
          notesDeltaJson: _isEdit
              ? (snapNotesChanged ? snapNotes.deltaJson : latest!.notesDeltaJson)
              : snapNotes.deltaJson,
          notesPlainText: _isEdit
              ? (snapNotesChanged ? snapNotes.plainText : latest!.notesPlainText)
              : snapNotes.plainText,
          notesUpdatedAt: _isEdit
              ? (snapNotesChanged
                  ? (snapNotes.plainText != null ? nowMs : null)
                  : latest!.notesUpdatedAt)
              : (snapNotes.plainText != null ? nowMs : null),
          createdAt: _isEdit ? latest!.createdAt : nowMs,
          updatedAt: nowMs,
        );

        saved = await mediaRepo.upsertEntry(entry, tagIds: tagIds);
      } finally {
        for (final filename in reservedFilenames) {
          posterStorage.releaseFilename(filename);
        }
      }

      // Best-effort cleanup of replaced or removed poster file after DB commit.
      if (oldPosterPath != null && oldPosterPath != finalPosterPath) {
        try {
          await posterStorage.deleteFile(oldPosterPath);
        } catch (_) {
          // Never fail a completed metadata save due to file cleanup errors.
        }
      }

      // Evict cached FileImage entries so replaced/re-added posters sharing
      // the <entryId>_poster.jpg filename refresh immediately in the UI.
      if (finalPosterPath != null) {
        await _evictPosterCache(posterStorage, finalPosterPath);
      }
      if (oldPosterPath != null && oldPosterPath != finalPosterPath) {
        await _evictPosterCache(posterStorage, oldPosterPath);
      }

      recordLocalDataMutation(container);

      if (galleryPosterFailed) {
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(content: Text(l10n.entryPosterSaveFailed)),
        );
      } else if (tmdbImageDownloadFailed) {
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(content: Text(l10n.entryImageDownloadFailed)),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (error) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text('$error')));
      if (mounted) {
        setState(() {
          _isSaving = false;
          _notesController.readOnly = false;
        });
      }
    }
  }

  Future<void> _evictPosterCache(
    PosterStorageService posterStorage,
    String relativePath,
  ) async {
    final file = posterStorage.resolveFile(relativePath);
    if (file == null) return;
    await AppImageCache.evictFileAndBuckets(file);
  }

  static int? _parseOptionalInt(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }

  static DateTime? _parseIsoDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
  }

  static String _formatIsoDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  bool _hasVisiblePoster(PosterStorageService posterStorage) {
    if (_pickedPosterBytes != null) return true;
    if (_posterRemoved) return false;
    final existingFile = posterStorage.resolveExistingFileSync(
      widget.existingEntry?.posterPath,
    );
    if (existingFile != null) return true;
    if (!_isEdit && widget.prefillTmdb?.posterUrl != null) return true;
    return false;
  }

  Widget _buildPosterPreview(PosterStorageService posterStorage) {
    Widget child;
    if (_pickedPosterBytes != null) {
      child = Image.memory(
        _pickedPosterBytes!,
        fit: BoxFit.cover,
        cacheWidth: AppImageCache.formPickedPreviewWidth,
        errorBuilder: (_, _, _) => const _PosterPlaceholder(),
      );
    } else if (_posterRemoved) {
      child = const _PosterPlaceholder();
    } else {
      final existingFile = posterStorage.resolveExistingFileSync(
        widget.existingEntry?.posterPath,
      );
      if (existingFile != null) {
        // Keep unresized FileImage here so edit cache-eviction checks match
        // FileImage(posterFile) directly.
        child = Image.file(
          existingFile,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _PosterPlaceholder(),
        );
      } else if (!_isEdit && widget.prefillTmdb?.posterUrl != null) {
        child = Image.network(
          widget.prefillTmdb!.posterUrl!,
          fit: BoxFit.cover,
          cacheWidth: AppImageCache.formPickedPreviewWidth,
          errorBuilder: (_, _, _) => const _PosterPlaceholder(),
        );
      } else {
        child = const _PosterPlaceholder();
      }
    }

    final colors = context.scenemaColors;
    return Container(
      width: 96,
      height: 144,
      decoration: BoxDecoration(
        color: colors.elevatedSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.scenemaColors;
    final posterStorage = ref.watch(posterStorageServiceProvider);
    final hasPoster = _hasVisiblePoster(posterStorage);
    final sortedTagEntries = _availableTags.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          _isEdit ? l10n.entryEditTitle : l10n.entryNewTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              key: const Key('entry_save_button'),
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.primary,
                      ),
                    )
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                      ),
                      child: Text(
                        l10n.actionSave,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            controller: _formScrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _buildPosterPreview(posterStorage),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            key: const Key('entry_pick_poster_button'),
                            onPressed: _isSaving ? null : _pickPoster,
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: Text(l10n.entryPickPoster),
                          ),
                          if (hasPoster)
                            TextButton.icon(
                              key: const Key('entry_remove_poster_button'),
                              onPressed: _isSaving ? null : _removePoster,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                              ),
                              label: Text(l10n.entryRemovePoster),
                              style: TextButton.styleFrom(
                                foregroundColor: colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: const Key('entry_title_field'),
                  controller: _titleController,
                  enabled: !_isSaving,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.entryFieldTitle,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.entryFieldTitleRequired;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),
                _SectionLabel(l10n.entryFieldType),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(l10n.filterMovie),
                      selected: _mediaType == MediaType.movie,
                      onSelected: (_isSaving || _isTmdbLinked)
                          ? null
                          : (_) => setState(() {
                              _mediaType = MediaType.movie;
                            }),
                    ),
                    ChoiceChip(
                      label: Text(l10n.filterSeries),
                      selected: _mediaType == MediaType.series,
                      onSelected: (_isSaving || _isTmdbLinked)
                          ? null
                          : (_) => setState(() {
                              _mediaType = MediaType.series;
                            }),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _SectionLabel(l10n.entryFieldStatus),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: Text(l10n.statusWatched),
                      selected: _watchStatus == WatchStatus.watched,
                      onSelected: _isSaving
                          ? null
                          : (_) => setState(() {
                              _watchStatus = WatchStatus.watched;
                            }),
                    ),
                    ChoiceChip(
                      label: Text(l10n.statusWatching),
                      selected: _watchStatus == WatchStatus.watching,
                      onSelected: _isSaving
                          ? null
                          : (_) => setState(() {
                              _watchStatus = WatchStatus.watching;
                            }),
                    ),
                    ChoiceChip(
                      label: Text(l10n.statusWantToWatch),
                      selected: _watchStatus == WatchStatus.wantToWatch,
                      onSelected: _isSaving
                          ? null
                          : (_) => setState(() {
                              _watchStatus = WatchStatus.wantToWatch;
                            }),
                    ),
                    ChoiceChip(
                      label: Text(l10n.statusUpcoming),
                      selected: _watchStatus == WatchStatus.upcoming,
                      onSelected: _isSaving
                          ? null
                          : (_) => setState(() {
                              _watchStatus = WatchStatus.upcoming;
                            }),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _SectionLabel(l10n.entryFieldRating),
                const SizedBox(height: 8),
                _PickerTile(
                  key: const Key('entry_rating_field'),
                  icon: Icons.star_rounded,
                  iconColor: _userRating != null
                      ? colors.ratingStar
                      : colors.textSecondary,
                  label: _userRating != null
                      ? '${_userRating!.toStringAsFixed(1)} / 10'
                      : l10n.detailNotRated,
                  labelColor: _userRating != null
                      ? colors.ratingStar
                      : colors.textSecondary,
                  onTap: _isSaving ? null : _pickRating,
                ),
                const SizedBox(height: 18),
                _SectionLabel(l10n.entryFieldWatchedDate),
                const SizedBox(height: 8),
                _PickerTile(
                  key: const Key('entry_watched_date_field'),
                  icon: Icons.calendar_today_outlined,
                  iconColor: colors.textSecondary,
                  label: _watchedDate != null
                      ? _formatIsoDate(_watchedDate!)
                      : '—',
                  labelColor: _watchedDate != null
                      ? colors.textPrimary
                      : colors.textSecondary,
                  onTap: _isSaving ? null : _pickWatchedDate,
                  trailing: _watchedDate != null
                      ? IconButton(
                          key: const Key('entry_clear_date_button'),
                          tooltip: l10n.entryClearDate,
                          onPressed: _isSaving
                              ? null
                              : () => setState(() {
                                  _watchedDate = null;
                                }),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: colors.textSecondary,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1);
                    final stackVertically =
                        constraints.maxWidth < 400 || textScale > 1.3;

                    final yearField = TextFormField(
                      key: const Key('entry_year_field'),
                      controller: _yearController,
                      enabled: !_isSaving,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.entryFieldReleaseYear,
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) return null;
                        final parsed = int.tryParse(trimmed);
                        if (parsed == null || parsed < 1888 || parsed > 2100) {
                          return l10n.entryInvalidYear;
                        }
                        return null;
                      },
                    );

                    final runtimeField = TextFormField(
                      key: const Key('entry_runtime_field'),
                      controller: _runtimeController,
                      enabled: !_isSaving,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.entryFieldRuntime,
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) return null;
                        final parsed = int.tryParse(trimmed);
                        if (parsed == null || parsed <= 0) {
                          return l10n.entryInvalidRuntime;
                        }
                        return null;
                      },
                    );

                    if (stackVertically) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          yearField,
                          const SizedBox(height: 14),
                          runtimeField,
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: yearField),
                        const SizedBox(width: 12),
                        Expanded(child: runtimeField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                _SectionLabel(l10n.entryFieldTags),
                const SizedBox(height: 8),
                if (sortedTagEntries.isNotEmpty) ...<Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final entry in sortedTagEntries)
                        FilterChip(
                          label: Text(entry.value),
                          selected: _selectedTagKeys.contains(entry.key),
                          onSelected: _isSaving
                              ? null
                              : (selected) {
                                  setState(() {
                                    if (selected) {
                                      _selectedTagKeys.add(entry.key);
                                    } else {
                                      _selectedTagKeys.remove(entry.key);
                                    }
                                  });
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                LayoutBuilder(
                  builder: (context, constraints) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1);
                    final stackTagInput =
                        constraints.maxWidth < 340 || textScale > 1.4;

                    final tagInput = TextField(
                      key: const Key('entry_new_tag_field'),
                      controller: _newTagController,
                      enabled: !_isSaving,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addInlineTag(),
                      decoration: InputDecoration(
                        hintText: l10n.entryTagNameHint,
                      ),
                    );

                    final addTagButton = OutlinedButton.icon(
                      key: const Key('entry_add_tag_button'),
                      onPressed: _isSaving ? null : _addInlineTag,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(l10n.entryAddTag),
                    );

                    if (stackTagInput) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          tagInput,
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: addTagButton,
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: <Widget>[
                        Expanded(child: tagInput),
                        const SizedBox(width: 8),
                        addTagButton,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                TextFormField(
                  key: const Key('entry_synopsis_field'),
                  controller: _synopsisController,
                  enabled: !_isSaving,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: l10n.entryFieldSynopsis,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                Column(
                  key: _notesSectionKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _SectionLabel(l10n.notesTitle),
                    const SizedBox(height: 8),
                    NotesEditorField(
                      controller: _notesController,
                      focusNode: _notesFocusNode,
                      scrollController: _notesScrollController,
                      enabled: !_isSaving,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: colors.textSecondary,
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return Material(
      color: colors.elevatedSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    final colors = context.scenemaColors;
    return ColoredBox(
      color: colors.elevatedSurface,
      child: Center(
        child: Icon(
          Icons.movie_outlined,
          size: 32,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}
