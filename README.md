# Морской бой (консоль)

Простой консольный проект "Морской бой" на Dart.

Файлы и назначение:
- `bin/battleship.dart` — консольный запуск, ввод игрока, отображение, цикл игры.
- `lib/battleship_engine.dart` — игровой движок: доски, корабли, обработка выстрелов, события.
- `lib/ai_isolate.dart` — логика ИИ, запускаемая в отдельном `Isolate`.
- `docs/async_design.md` — обоснование использования `Future`, `Stream` и `Isolate`.

Как запустить:
```bash
dart pub get
dart run bin/battleship.dart
```