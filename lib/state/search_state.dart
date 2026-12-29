import 'package:flutter/material.dart';
import 'package:tsacdop/type/search_api/search_genre.dart';

import '../type/search_api/searchpodcast.dart';

class SearchState extends ChangeNotifier {
  final List<OnlinePodcast?> _subscribedList = [];
  // OnlinePodcast.== compares only `id` (while hashCode mixes `title`),
  // so indexing by `id` matches `List.contains` semantics in O(1).
  final Set<String?> _subscribedIds = {};
  bool _hasNullSubscribed = false;
  int _indexedLength = 0;

  bool _update = false;
  List<OnlinePodcast?> get subscribedList => _subscribedList;
  bool get update => _update;
  OnlinePodcast? _selectedPodcast;
  OnlinePodcast? get selectedPodcast => _selectedPodcast;
  Genre? _genre;
  Genre? get genre => _genre;

  void _syncIndexIfNeeded() {
    if (_indexedLength == _subscribedList.length) return;
    _subscribedIds.clear();
    _hasNullSubscribed = false;
    for (final podcast in _subscribedList) {
      if (podcast == null) {
        _hasNullSubscribed = true;
      } else {
        _subscribedIds.add(podcast.id);
      }
    }
    _indexedLength = _subscribedList.length;
  }

  set selectedPodcast(OnlinePodcast? podcast) {
    if (identical(_selectedPodcast, podcast)) return;
    _selectedPodcast = podcast;
    notifyListeners();
  }

  set setGenre(Genre genre) {
    if (_genre == genre) return;
    _genre = genre;
    notifyListeners();
  }

  bool isSubscribed(OnlinePodcast? podcast) {
    _syncIndexIfNeeded();
    if (podcast == null) return _hasNullSubscribed;
    return _subscribedIds.contains(podcast.id);
  }

  void clearSelect() {
    if (_selectedPodcast == null) return;
    _selectedPodcast = null;
    notifyListeners();
  }

  void clearList() {
    _subscribedList.clear();
    _subscribedIds.clear();
    _hasNullSubscribed = false;
    _indexedLength = 0;
  }

  void clearGenre() {
    if (_genre == null) return;
    _genre = null;
    notifyListeners();
  }

  void addPodcast(OnlinePodcast? podcast) {
    if (isSubscribed(podcast)) return;
    _subscribedList.add(podcast);
    if (podcast == null) {
      _hasNullSubscribed = true;
    } else {
      _subscribedIds.add(podcast.id);
    }
    _indexedLength = _subscribedList.length;
    _update = !_update;
    notifyListeners();
  }
}
