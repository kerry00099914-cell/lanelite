# Lane Lite — iOS 12

Лёгкий музыкальный плеер на UIKit (iOS 12.0+).

## Что умеет
- поиск музыки (iTunes Search API, без ключей и регистрации);
- список с обложками, тап по треку — воспроизведение;
- пауза, перемотка, следующий/предыдущий трек, автопереход;
- фоновое воспроизведение и управление с экрана блокировки;
- избранное на устройстве.

## Ограничение
iTunes API отдаёт только 30-секундные превью. Для полных треков нужен другой
источник: реализуй протокол `MusicService` (см. `ITunesMusicService.swift`)
и подставь его в `PlayerViewController`.

## Сборка без Mac
Залей проект в GitHub: workflow `.github/workflows/build.yml` соберёт
неподписанный `LaneLite.ipa` (Actions → Artifacts). Установить на iPhone —
через Sideloadly. С Mac: открыть `LaneLite.xcodeproj`, выбрать Team, Run.
