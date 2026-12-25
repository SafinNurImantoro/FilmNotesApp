import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/providers/app_providers.dart';
import '../../data/db/models/media_entry.dart';
import '../../data/db/models/tag.dart';

class EntryFilterNotifier extends StateNotifier<EntryFilter> {
  EntryFilterNotifier() : super(const EntryFilter());

  void setQuery(String query) {
    if (state.query == query) {
      return;
    }
    state = state.copyWith(query: query);
  }

  void setMediaType(MediaType? mediaType) {
    if (state.mediaType == mediaType) {
      return;
    }
    state = state.copyWith(mediaType: mediaType);
  }

  void toggleFavoriteOnly() {
    state = state.copyWith(favoriteOnly: !state.favoriteOnly);
  }

  void setFavoriteOnly(bool value) {
    if (state.favoriteOnly == value) {
      return;
    }
    state = state.copyWith(favoriteOnly: value);
  }

  void setStatus(WatchStatus? status) {
    if (state.status == status) {
      return;
    }
    state = state.copyWith(status: status);
  }

  void toggleUpcoming() {
    setStatus(
      state.status == WatchStatus.upcoming ? null : WatchStatus.upcoming,
    );
  }

  void selectTag(int? tagId) {
    final nextTagId = state.tagId == tagId ? null : tagId;
    if (state.tagId == nextTagId) {
      return;
    }
    state = state.copyWith(tagId: nextTagId);
  }

  void clearTag() {
    if (state.tagId == null) {
      return;
    }
    state = state.copyWith(tagId: null);
  }

  void setSortOrder(SortOrder sortOrder) {
    if (state.sortOrder == sortOrder) {
      return;
    }
    state = state.copyWith(sortOrder: sortOrder);
  }

  void resetFilters() {
    state = EntryFilter(sortOrder: state.sortOrder);
  }
}

final entryFilterProvider =
    StateNotifierProvider<EntryFilterNotifier, EntryFilter>((ref) {
      return EntryFilterNotifier();
    });

final filteredEntriesProvider = FutureProvider<List<MediaEntry>>((ref) {
  ref.watch(dataVersionProvider);
  final filter = ref.watch(entryFilterProvider);
  return ref.watch(mediaRepositoryProvider).queryHomeSummaries(filter);
});

final totalEntryCountProvider = FutureProvider<int>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(mediaRepositoryProvider).countEntries();
});

final allTagsProvider = FutureProvider<List<Tag>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(tagRepositoryProvider).getAllTags();
});
