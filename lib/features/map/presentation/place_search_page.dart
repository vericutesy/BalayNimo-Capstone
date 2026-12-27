import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/map/domain/place.dart';
import 'package:balaynimo/features/map/presentation/map_providers.dart';

/// Search for a city, barangay, school, workplace or landmark.
/// Pops with the chosen [Place].
class PlaceSearchPage extends ConsumerStatefulWidget {
  const PlaceSearchPage({super.key, this.title = 'Search a place'});
  final String title;

  @override
  ConsumerState<PlaceSearchPage> createState() => _PlaceSearchPageState();
}

class _PlaceSearchPageState extends ConsumerState<PlaceSearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;
  int _requestId = 0;
  List<Place> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 3) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    // Nominatim allows 1 request per second; wait for the user to pause typing.
    _debounce = Timer(const Duration(milliseconds: 700), () => _search(text));
  }

  Future<void> _search(String text) async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(geocodingServiceProvider).search(text);
      if (!mounted || id != _requestId) {
        return; // a newer search superseded this one
      }
      setState(() {
        _results = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = const [];
        _loading = false;
        _error = Failure.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          textInputAction: TextInputAction.search,
          onSubmitted: (t) {
            _debounce?.cancel();
            if (t.trim().length >= 3) _search(t);
          },
          decoration: InputDecoration(
            hintText: 'School, workplace, barangay, landmark...',
            border: InputBorder.none,
            filled: false,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _controller.clear();
                      _onChanged('');
                    },
                  ),
          ),
        ),
      ),
      body: Column(children: [
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Expanded(
          child: _results.isEmpty && !_loading && _error == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _controller.text.trim().length < 3
                          ? 'Type at least 3 letters.'
                          : 'No places found.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final p = _results[i];
                    return ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(p.shortLabel),
                      subtitle: Text(p.label,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.of(context).pop(p),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
