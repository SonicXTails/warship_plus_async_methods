import 'dart:async';
import 'dart:math';

enum CellState { empty, ship, miss, hit }

class Coord {
  final int r, c;
  Coord(this.r, this.c);
  @override
  String toString() => '${String.fromCharCode(65 + r)}${c + 1}';
  @override
  bool operator ==(Object other) => other is Coord && other.r == r && other.c == c;
  @override
  int get hashCode => r * 31 + c;
}

class Ship {
  final List<Coord> parts;
  Ship(this.parts);
  bool isSunk(Set<Coord> hits) => parts.every((p) => hits.contains(p));
}

class GameEvent {
  final String type; // 'shot', 'result', 'win', etc
  final dynamic data;
  GameEvent(this.type, this.data);
}

class Board {
  final int size;
  final List<List<CellState>> grid;
  final List<Ship> ships = [];
  final Set<Coord> hits = {};

  Board(this.size) : grid = List.generate(size, (_) => List.filled(size, CellState.empty));

  bool placeShipRandom(int length, Random rnd) {
    for (int tries = 0; tries < 100; tries++) {
      bool horiz = rnd.nextBool();
      int r = rnd.nextInt(size - (horiz ? 0 : length - 1));
      int c = rnd.nextInt(size - (horiz ? length - 1 : 0));
      List<Coord> parts = [];
      bool ok = true;
      for (int i = 0; i < length; i++) {
        int rr = r + (horiz ? 0 : i);
        int cc = c + (horiz ? i : 0);
        if (grid[rr][cc] != CellState.empty) { ok = false; break; }
        parts.add(Coord(rr, cc));
      }
      if (!ok) continue;
      for (var p in parts) grid[p.r][p.c] = CellState.ship;
      ships.add(Ship(parts));
      return true;
    }
    return false;
  }

  // Manual placement: place at start with orientation 'H' or 'V'. Returns false if cannot place.
  bool placeShipAt(int startR, int startC, int length, bool horiz) {
    if (horiz) {
      if (startC + length > size) return false;
    } else {
      if (startR + length > size) return false;
    }
    List<Coord> parts = [];
    for (int i = 0; i < length; i++) {
      int rr = startR + (horiz ? 0 : i);
      int cc = startC + (horiz ? i : 0);
      if (grid[rr][cc] != CellState.empty) return false;
      parts.add(Coord(rr, cc));
    }
    for (var p in parts) grid[p.r][p.c] = CellState.ship;
    ships.add(Ship(parts));
    return true;
  }

  // Mark adjacent cells around a ship as miss (used after sinking)
  void markAdjacentAroundShip(Ship ship) {
    final deltas = [-1, 0, 1];
    for (var p in ship.parts) {
      for (var dr in deltas) {
        for (var dc in deltas) {
          int rr = p.r + dr;
          int cc = p.c + dc;
          if (rr >= 0 && rr < size && cc >= 0 && cc < size) {
            if (grid[rr][cc] == CellState.empty) grid[rr][cc] = CellState.miss;
          }
        }
      }
    }
  }

  bool allSunk() => ships.every((s) => s.isSunk(hits));

  CellState at(int r, int c) => grid[r][c];

  String render({bool reveal = false}) {
    final sb = StringBuffer();
    sb.writeln('   ' + List.generate(size, (i) => '${i + 1}'.padLeft(2)).join(' '));
    for (int r = 0; r < size; r++) {
      sb.write('${String.fromCharCode(65 + r)} ');
      for (int c = 0; c < size; c++) {
        var s = grid[r][c];
        String ch = '.';
        if (s == CellState.empty) ch = '.';
        if (s == CellState.ship) ch = reveal ? 'S' : '.';
        if (s == CellState.miss) ch = 'o';
        if (s == CellState.hit) ch = 'X';
        sb.write(' ${ch} ');
      }
      sb.writeln();
    }
    return sb.toString();
  }
}

class BattleshipEngine {
  final int size;
  final Board playerBoard;
  final Board aiBoard;
  final StreamController<GameEvent> _events = StreamController.broadcast();
  Stream<GameEvent> get events => _events.stream;
  // Simple stats
  int playerShots = 0;
  int playerHits = 0;
  int aiShots = 0;
  int aiHits = 0;

  BattleshipEngine({this.size = 8})
      : playerBoard = Board(size),
        aiBoard = Board(size);

  Future<void> setupRandomBoards() async {
    // Setup may be CPU/light IO-bound; return a Future so caller can await
    final rnd = Random();
    // Ship sizes: 4,3,3,2,2 (simple)
    final ships = [4, 3, 3, 2, 2];
    for (var len in ships) {
      playerBoard.placeShipRandom(len, rnd);
      aiBoard.placeShipRandom(len, rnd);
    }
    _events.add(GameEvent('setup', {'size': size}));
  }

  // Fire at opponent board; isPlayerShot indicates whether player shot AI or vice versa
  Future<String> fireAt(Board target, Coord coord, {required bool isPlayerShot}) async {
    // We wrap shot handling in a Future to allow asynchronous delays or integration
    return Future(() {
      int r = coord.r, c = coord.c;
      var cur = target.grid[r][c];
      if (cur == CellState.hit || cur == CellState.miss) {
        return 'repeat';
      }
      // Считаем выстрел как попытку (до определения попадания/промаха)
      if (isPlayerShot) playerShots++; else aiShots++;
      if (cur == CellState.ship) {
        target.grid[r][c] = CellState.hit;
        target.hits.add(coord);
        if (isPlayerShot) playerHits++; else aiHits++;
        _events.add(GameEvent('hit', {'coord': coord, 'byPlayer': isPlayerShot}));
        // If ship sunk, mark adjacency
        for (var ship in target.ships) {
          if (ship.parts.any((p) => p == coord) && ship.isSunk(target.hits)) {
            target.markAdjacentAroundShip(ship);
            _events.add(GameEvent('sunk', {'ship': ship, 'byPlayer': isPlayerShot}));
          }
        }
        if (target.allSunk()) {
          _events.add(GameEvent('win', {'winnerIsPlayer': isPlayerShot}));
        }
        return 'hit';
      } else {
        target.grid[r][c] = CellState.miss;
        _events.add(GameEvent('miss', {'coord': coord, 'byPlayer': isPlayerShot}));
        return 'miss';
      }
    });
  }

  void dispose() {
    _events.close();
  }

  // Reset boards and stats
  void reset({bool randomSetup = true}) {
    playerBoard.ships.clear();
    aiBoard.ships.clear();
    for (var row in playerBoard.grid) row.fillRange(0, row.length, CellState.empty);
    for (var row in aiBoard.grid) row.fillRange(0, row.length, CellState.empty);
    playerBoard.hits.clear();
    aiBoard.hits.clear();
    playerShots = playerHits = aiShots = aiHits = 0;
    if (randomSetup) {
      final rnd = Random();
      final ships = [4, 3, 3, 2, 2];
      for (var len in ships) {
        playerBoard.placeShipRandom(len, rnd);
        aiBoard.placeShipRandom(len, rnd);
      }
    }
    _events.add(GameEvent('reset', {'size': size}));
  }

  String statsString() {
    String playerAcc = playerShots > 0 ? (playerHits / playerShots * 100).toStringAsFixed(1) : '0.0';
    String aiAcc = aiShots > 0 ? (aiHits / aiShots * 100).toStringAsFixed(1) : '0.0';
    return 'Выстрелов игрока: $playerShots, попаданий: $playerHits (точность: $playerAcc%)\nВыстрелов ИИ: $aiShots, попаданий: $aiHits (точность: $aiAcc%)';
  }
}
