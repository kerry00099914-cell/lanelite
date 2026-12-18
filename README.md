# Lane Lite — iOS 12

Лёгкий музыкальный плеер на UIKit (iOS 12.2+).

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


## Lane Lite v3 additions
- локальная история последних 30 поисковых запросов;
- отдельный экран «Сейчас играет» с крупной обложкой и управлением;
- встроенный браузер на WKWebView с адресной строкой и поиском;
- исходные поиск, очередь, мини-плеер, избранное и управление с экрана блокировки сохранены.

Браузер предназначен для открытия обычных веб-страниц и не извлекает аудиопотоки
из защищённых музыкальных сервисов.


## Lane Lite v4 Preview — compatibility and source notes

- Internet Archive results are filtered to records declaring public-domain/CC0, CC BY, or CC BY-SA licensing metadata.
- Archive audio selection is limited to MP3, M4A, M4B, AAC, and WAV files for better compatibility with AVPlayer on older iOS versions. OGG and FLAC are intentionally excluded.
- Internet Archive thumbnail URLs use the Archive image service. Some items may not have artwork.
- iTunes Search API remains the metadata and preview source; iTunes previews are still short previews.
- This project targets iOS 12.0. Swift syntax parsing is not a substitute for an Xcode build or device test.

## v4.2 (+ v4.1) — iPhone 6 / iOS 12.x compatibility
- Deployment target 12.2: Swift-рантайм берётся из системы (`/usr/lib/swift`), поэтому нет краша `Library not loaded: @rpath/libswift*.dylib` при запуске.
- Явный `LD_RUNPATH_SEARCH_PATHS`, только `arm64`, без Bitcode, отключён неявный импорт Concurrency/StringProcessing.
- Иконка: полный набор размеров для iPhone, без альфа-канала.
- ATS: разрешены http-медиа и http-страницы во встроенном браузере.
- Убран force-unwrap URL в браузере (краш на нелатинских адресах).
- v4.2: сборка без оптимизаций (-Onone) — исключает ссылки на символы Swift, которых нет в рантайме iOS 12; защита от выхода за границы массива в таблице и от NaN в слайдере/перемотке.
- v5: новый дизайн (чёрная тема, закруглённые элементы, белая круглая кнопка плей, тонкий слайдер, крупный заголовок, иконка по макету). Логика приложения не менялась.
- v5.1: поиск Internet Archive переработан — поиск по словам (а не точной фразе), до 40 раздач, до 12 треков из альбома, устойчивый разбор ответа (автор/название могут быть массивом). Фильтр: свободные лицензии и коллекции Archive для стриминга (etree, netlabels, 78rpm, opensource_audio).
- v6: нижняя панель вкладок (Главная / Поиск / Избранное / История), главная с блоками «Недавно слушали» и «Популярное», кнопки «перемешать» и «повтор» (выкл → все → один трек) на экране «Сейчас играет», лёгкая вибрация на кнопках. Браузер — иконка-глобус справа вверху, «Сейчас играет» — по нажатию на название трека в плеере.
