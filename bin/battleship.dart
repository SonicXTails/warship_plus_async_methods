import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:dart_2/battleship_engine.dart';
import 'package:dart_2/ai_isolate.dart';

Future<void> main(List<String> args) async {
  // Outer replay loop
  while (true) {
    final engine = BattleshipEngine(size: 8);
    final aiKnown = List.generate(engine.size, (_) => List.filled(engine.size, -1));

    // Подписка на события (все сообщения — на русском)
    engine.events.listen((e) {
      if (e.type == 'setup') stdout.writeln('Доски подготовлены. Игра начинается.');
      if (e.type == 'hit') {
        final coord = e.data['coord'] as Coord;
        final byPlayer = e.data['byPlayer'] as bool;
        stdout.writeln('${byPlayer ? 'Игрок' : 'ИИ'} попал в $coord');
        if (!byPlayer) aiKnown[coord.r][coord.c] = 1;
      }
      if (e.type == 'miss') {
        final coord = e.data['coord'] as Coord;
        final byPlayer = e.data['byPlayer'] as bool;
        stdout.writeln('${byPlayer ? 'Игрок' : 'ИИ'} промахнулся в $coord');
        if (!byPlayer) aiKnown[coord.r][coord.c] = 0;
      }
      if (e.type == 'sunk') {
        final byPlayer = e.data['byPlayer'] as bool;
        stdout.writeln(byPlayer ? 'Игрок потопил корабль!' : 'ИИ потопил корабль!');
      }
      if (e.type == 'win') {
        final winner = e.data['winnerIsPlayer'] as bool;
        stdout.writeln(winner ? 'Игрок победил! 🎉' : 'ИИ победил! 💀');
      }
    });

    await engine.setupRandomBoards();

    stdout.writeln('Добро пожаловать в Морской бой (консоль).');
    stdout.writeln('Введите координаты, например A1, B3. Ряды A-${String.fromCharCode(64+engine.size)}');

    // Choose mode
    stdout.writeln('Выберите режим: 1) Против ИИ  2) Два игрока');
    String? modeLine = stdin.readLineSync();
    final vsAi = modeLine != '2';

    final shipSizes = [4,3,3,2,2];

    // Player placement
    stdout.writeln('\nРазместите корабли. Введите R для случайной расстановки или размещайте вручную.');
    stdout.write('Случайная расстановка? (Y/N): ');
    String? rp = stdin.readLineSync();
    final playerRandom = (rp ?? '').trim().toUpperCase() == 'Y' || (rp ?? '').trim().toUpperCase() == 'R';
    if (playerRandom) {
      engine.playerBoard.ships.clear();
      engine.playerBoard.grid.forEach((row) => row.fillRange(0, row.length, CellState.empty));
      final rnd = Random();
      for (var len in shipSizes) engine.playerBoard.placeShipRandom(len, rnd);
    } else {
      engine.playerBoard.ships.clear();
      engine.playerBoard.grid.forEach((row) => row.fillRange(0, row.length, CellState.empty));
      for (var len in shipSizes) {
        while (true) {
          stdout.writeln('Разместить корабль длины $len');
          stdout.write('Введите начальную координату (например A1): ');
          String? s = stdin.readLineSync();
          if (s == null) return;
          s = s.trim().toUpperCase();
          final m = RegExp(r'^([A-Z])(\d+)$').firstMatch(s);
          if (m == null) { stdout.writeln('Неверная координата'); continue; }
          int r = m.group(1)!.codeUnitAt(0) - 65;
          int c = int.parse(m.group(2)!) - 1;
          stdout.write('Ориентация H или V: ');
          String? o = stdin.readLineSync();
          if (o == null) return;
          o = o.trim().toUpperCase();
          bool horiz = o == 'H';
          if (r < 0 || r >= engine.size || c < 0 || c >= engine.size) { stdout.writeln('Вне диапазона'); continue; }
          if (!engine.playerBoard.placeShipAt(r, c, len, horiz)) { stdout.writeln('Нельзя разместить корабль здесь, попробуйте ещё раз'); continue; }
          stdout.writeln('Размещено.');
          break;
        }
      }
    }

    // Opponent placement
    if (!vsAi) {
      stdout.writeln('\nРазмещение игрока 2: случайно? (Y/N): ');
      String? rp2 = stdin.readLineSync();
      final p2random = (rp2 ?? '').trim().toUpperCase() == 'Y';
      if (p2random) {
        engine.aiBoard.ships.clear();
        engine.aiBoard.grid.forEach((row) => row.fillRange(0, row.length, CellState.empty));
        final rnd = Random();
        for (var len in shipSizes) engine.aiBoard.placeShipRandom(len, rnd);
      } else {
        engine.aiBoard.ships.clear();
        engine.aiBoard.grid.forEach((row) => row.fillRange(0, row.length, CellState.empty));
        for (var len in shipSizes) {
          while (true) {
            stdout.writeln('Игрок 2: разместите корабль длины $len');
            stdout.write('Введите начальную координату (например A1): ');
            String? s = stdin.readLineSync();
            if (s == null) return;
            s = s.trim().toUpperCase();
            final m = RegExp(r'^([A-Z])(\d+)$').firstMatch(s);
            if (m == null) { stdout.writeln('Неверная координата'); continue; }
            int r = m.group(1)!.codeUnitAt(0) - 65;
            int c = int.parse(m.group(2)!) - 1;
            stdout.write('Ориентация H или V: ');
            String? o = stdin.readLineSync();
            if (o == null) return;
            o = o.trim().toUpperCase();
            bool horiz = o == 'H';
            if (r < 0 || r >= engine.size || c < 0 || c >= engine.size) { stdout.writeln('Вне диапазона'); continue; }
            if (!engine.aiBoard.placeShipAt(r, c, len, horiz)) { stdout.writeln('Нельзя разместить корабль здесь, попробуйте ещё раз'); continue; }
            stdout.writeln('Размещено.');
            break;
          }
        }
      }
    }

    // Main game loop
    while (true) {
      stdout.writeln('\nВаш вид доски противника:');
      stdout.writeln(engine.aiBoard.render(reveal: false));
      stdout.write('Введите цель: ');
      String? line = stdin.readLineSync();
      if (line == null) break;
      line = line.trim().toUpperCase();
      if (line.isEmpty) continue;
      if (line == 'SHOW') {
        stdout.writeln('Доска игрока (для отладки):');
        stdout.writeln(engine.playerBoard.render(reveal: true));
        continue;
      }
      final match = RegExp(r'^([A-Z])(\d+)$').firstMatch(line);
      if (match == null) {
        stdout.writeln('Неверный формат. Используйте A1');
        continue;
      }
      int r = match.group(1)!.codeUnitAt(0) - 65;
      int c = int.parse(match.group(2)!) - 1;
      if (r < 0 || r >= engine.size || c < 0 || c >= engine.size) {
        stdout.writeln('Вне диапазона');
        continue;
      }
      final coord = Coord(r, c);
      final res = await engine.fireAt(engine.aiBoard, coord, isPlayerShot: true);
      if (res == 'repeat') {
        stdout.writeln('Вы уже стреляли в эту клетку.');
        continue;
      }
      String resStr = res == 'hit' ? 'Попадание' : res == 'miss' ? 'Промах' : 'Повтор';
      stdout.writeln('Результат: $resStr');
      stdout.writeln(engine.aiBoard.render(reveal: false));
      if (engine.aiBoard.allSunk()) break;

      if (vsAi) {
        stdout.writeln('ИИ думает...');
        final receive = ReceivePort();
        final msg = {'sendPort': receive.sendPort, 'size': engine.size, 'known': aiKnown};
        await Isolate.spawn(aiEntryPoint, msg);
        Map? choice;
        try {
          choice = await receive.first.timeout(Duration(seconds: 3)) as Map?;
        } catch (_) {
          final rn = Random();
          choice = {'r': rn.nextInt(engine.size), 'c': rn.nextInt(engine.size)};
        }
        receive.close();
        await Future.delayed(Duration(milliseconds: 700));
        final aiCoord = Coord(choice!['r'] as int, choice['c'] as int);
        final aiRes = await engine.fireAt(engine.playerBoard, aiCoord, isPlayerShot: false);
        if (aiRes == 'hit') aiKnown[aiCoord.r][aiCoord.c] = 1;
        if (aiRes == 'miss') aiKnown[aiCoord.r][aiCoord.c] = 0;
        String aiResStr = aiRes == 'hit' ? 'Попадание' : aiRes == 'miss' ? 'Промах' : 'Повтор';
        stdout.writeln('ИИ стрелял в ${aiCoord}: $aiResStr');
        stdout.writeln('Ваша доска:');
        stdout.writeln(engine.playerBoard.render(reveal: true));
        if (engine.playerBoard.allSunk()) break;
      } else {
        stdout.writeln('\nХод игрока 2.');
        stdout.writeln(engine.playerBoard.render(reveal: false));
        stdout.write('Игрок 2, введите цель: ');
        String? l2 = stdin.readLineSync();
        if (l2 == null) break;
        l2 = l2.trim().toUpperCase();
        final m2 = RegExp(r'^([A-Z])(\d+)$').firstMatch(l2);
        if (m2 == null) { stdout.writeln('Неверный формат'); continue; }
        int r2 = m2.group(1)!.codeUnitAt(0) - 65;
        int c2 = int.parse(m2.group(2)!) - 1;
        final res2 = await engine.fireAt(engine.playerBoard, Coord(r2, c2), isPlayerShot: false);
        String res2Str = res2 == 'hit' ? 'Попадание' : res2 == 'miss' ? 'Промах' : 'Повтор';
        stdout.writeln('Результат хода игрока 2: $res2Str');
        stdout.writeln(engine.playerBoard.render(reveal: true));
        if (engine.playerBoard.allSunk()) break;
      }
    }

    // Игра окончена; показать статистику и предложить сыграть снова
    stdout.writeln('\n--- Игра окончена ---');
    stdout.writeln(engine.statsString());
    engine.dispose();
    stdout.write('Сыграть снова? (Y/N): ');
    String? again = stdin.readLineSync();
    if (again == null) break;
    if ((again.trim().toUpperCase()) != 'Y') break;
  }
  stdout.writeln('Спасибо за игру.');
}
