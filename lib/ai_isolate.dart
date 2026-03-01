import 'dart:isolate';
import 'dart:math';

// Message: {sendPort: SendPort, size: int, known: List<List<int>>}
// known matrix: -1 unknown, 0 miss, 1 hit
void aiEntryPoint(Map<String, dynamic> msg) {
  final SendPort reply = msg['sendPort'];
  final int size = msg['size'];
  final List<List<int>> known = (msg['known'] as List).map((row) => List<int>.from(row)).toList();
  final rnd = Random(DateTime.now().microsecondsSinceEpoch);

  // Simple heuristic: prefer neighbors of hits, otherwise random unknown
  List<Point<int>> candidates = [];
  // Hunt mode: if there's at least one hit, prefer neighbors of hits.
  for (int r = 0; r < size; r++) {
    for (int c = 0; c < size; c++) {
      if (known[r][c] == 1) {
        final deltas = [Point(-1,0), Point(1,0), Point(0,-1), Point(0,1)];
        for (var d in deltas) {
          int rr = r + d.x;
          int cc = c + d.y;
          if (rr >= 0 && rr < size && cc >= 0 && cc < size && known[rr][cc] == -1) {
            candidates.add(Point(rr, cc));
          }
        }
      }
    }
  }
  // If no immediate neighbors, try to look for aligned hits to continue line
  if (candidates.isEmpty) {
    for (int r = 0; r < size; r++) {
      for (int c = 0; c < size; c++) {
        if (known[r][c] == 1) {
          // check horizontal alignment
          if (c + 1 < size && known[r][c + 1] == 1) {
            if (c + 2 < size && known[r][c + 2] == -1) candidates.add(Point(r, c + 2));
            if (c - 1 >= 0 && known[r][c - 1] == -1) candidates.add(Point(r, c - 1));
          }
          // check vertical alignment
          if (r + 1 < size && known[r + 1][c] == 1) {
            if (r + 2 < size && known[r + 2][c] == -1) candidates.add(Point(r + 2, c));
            if (r - 1 >= 0 && known[r - 1][c] == -1) candidates.add(Point(r - 1, c));
          }
        }
      }
    }
  }
  if (candidates.isEmpty) {
    for (int r = 0; r < size; r++) {
      for (int c = 0; c < size; c++) {
        if (known[r][c] == -1) candidates.add(Point(r, c));
      }
    }
  }
  if (candidates.isEmpty) {
    reply.send({'r': 0, 'c': 0});
    return;
  }
  final pick = candidates[rnd.nextInt(candidates.length)];
  reply.send({'r': pick.x, 'c': pick.y});
}
