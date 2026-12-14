import 'dart:math';

enum QueueRepeat { off, all, one }

/// The tracks to play, in the order they are played.
class PlayQueue<T> {
  /// Starts at [start], or anywhere when shuffled without one.
  PlayQueue(List<T> items, {int? start, bool shuffled = false, Random? random})
    : assert(items.isNotEmpty),
      _items = List.of(items),
      _random = random ?? Random() {
    _order = List.generate(_items.length, (index) => index);
    _position = start ?? (shuffled ? _random.nextInt(_items.length) : 0);
    if (shuffled) toggleShuffle();
  }

  final List<T> _items;
  final Random _random;
  late List<int> _order;
  late int _position;
  bool _shuffled = false;
  QueueRepeat _repeat = QueueRepeat.off;

  List<T> get ordered => [for (final index in _order) _items[index]];

  /// Where [current] is in [ordered].
  int get position => _position;

  T get current => _items[_order[_position]];

  bool get shuffled => _shuffled;

  QueueRepeat get repeat => _repeat;

  /// The current track keeps playing, the others change order around it.
  void toggleShuffle() {
    final current = _order[_position];
    _shuffled = !_shuffled;
    if (_shuffled) {
      final others = [..._order]..remove(current);
      _order = [current, ...others..shuffle(_random)];
      _position = 0;
    } else {
      _order = List.generate(_items.length, (index) => index);
      _position = current;
    }
  }

  void cycleRepeat() {
    _repeat =
        QueueRepeat.values[(_repeat.index + 1) % QueueRepeat.values.length];
  }

  /// Skips forward. False when there is nothing after the current track.
  bool next() {
    if (_position + 1 < _order.length) {
      _position++;
    } else if (_repeat == QueueRepeat.all) {
      _position = 0;
    } else {
      return false;
    }
    return true;
  }

  /// False when there is nothing before the current track.
  bool previous() {
    if (_position > 0) {
      _position--;
    } else if (_repeat == QueueRepeat.all) {
      _position = _order.length - 1;
    } else {
      return false;
    }
    return true;
  }

  /// Follows a track that played to its end. False when the queue is over.
  bool advance() => _repeat == QueueRepeat.one || next();

  /// [position] is in [ordered].
  void jumpTo(int position) => _position = position;
}
