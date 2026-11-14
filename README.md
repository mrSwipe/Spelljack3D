# Spelljack 3D

Карточный рогалик с механикой блэкджека на **Godot 4.7** (GDScript) — 3D-развитие [Spelljack](../Spelljack) (Defold). Бой — те же правила и 42 карты: стол в 3D, над столом фигуры героя и врага.

**Кампания:** выберите одного из 6 героев (у каждого своя колода из 2–3 стихий и особенность) и пройдите 10 врагов подряд — у каждого врага своя колода и уникальная особенность. HP переносится между боями, после победы — лечение и 1 карта из 3 в колоду. Проиграли — герой выбывает до конца кампании, следующий забег — другим героем с начала.

Состояние: **играбельный драфт** — выбор героя, 10 боёв, награды, сохранение прогресса; модели героев и врагов — заглушки из примитивов.

## Документы

| Файл | Для кого | Что внутри |
|---|---|---|
| [CAMPAIGN.md](CAMPAIGN.md) | геймдизайн | Правила кампании, 6 героев и 10 врагов с колодами и особенностями, баланс по симуляции. **Генерируется** |
| [CARDS.md](CARDS.md) | геймдизайн | Правила боя, все 42 карты, статистика классических матчей |
| [GAME_RULES.md](GAME_RULES.md) | разработка | Обязательные правила кода |
| [DEVELOPMENT.md](DEVELOPMENT.md) | разработка | Структура, API модулей, сцены, тесты и отладка, журнал |

## Запуск

1. Godot 4.7 → **Import** → `project.godot` в этой папке.
2. **F5**. Экран выбора героя: клик по плите — карточка героя справа, **В БОЙ** (или двойной клик). В бою — **HIT** / **STAND**; после победы — **Взять** под одной из трёх карт (или **Пропустить**).

Прогресс сохраняется в `user://campaign.json` (macOS: `~/Library/Application Support/Godot/app_userdata/Spelljack3D/`). Начать кампанию заново — удалить этот файл или запустить с `-- --fresh`.

Отладка — **Project Settings → spelljack/debug** (включить Advanced Settings) или аргументы после `--`:

| Настройка | Аргумент | Что делает |
|---|---|---|
| `autoplay` | `--autoplay` | ИИ играет за героя, сам выбирает героя и награды — кампания идёт сама |
| `seed` | `--seed=7` | Фиксированный seed (0 — от времени) |
| `gallery` | `--gallery` | Вместо боя все 42 карты на столе |
| — | `--hero=druid --stage=9` | Сразу бой этим героем с врагом № 9 (id героев: knight, pyro, witch, cheat, assassin, druid) |
| — | `--fresh` | Не загружать сохранение |

Все модели героев и врагов разом: открыть и запустить (F6) `scenes/debug/model_gallery.tscn`.

## Сборка (Windows и macOS)

Пресеты уже в `export_presets.cfg`: **Windows Desktop** (x86_64, один `.exe` со встроенными данными) и **macOS** (universal — родной для Apple Silicon arm64 и Intel). Тесты, генераторы и `.md` в сборку не попадают. Сборки кладутся рядом с проектом, в `../Spelljack3D_builds/`.

1. Один раз: **Editor → Manage Export Templates → Download and Install** (шаблоны той же версии, что редактор).
2. **Project → Export…** → выбрать пресет → **Export Project…** (снять «Export With Debug» для релиза). Или **Export All…** — оба сразу.

Из терминала (macOS):

```bash
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
mkdir -p ../Spelljack3D_builds/windows ../Spelljack3D_builds/macos
$GODOT --headless --path . --export-release "Windows Desktop" ../Spelljack3D_builds/windows/Spelljack3D.exe
$GODOT --headless --path . --export-release "macOS" ../Spelljack3D_builds/macos/Spelljack3D.zip
```

macOS-сборка подписана ad-hoc, без нотаризации: на чужом Mac первый запуск — правый клик → «Открыть». Для `.app`/`.dmg` вместо `.zip` поменять расширение в пути экспорта.

## Тесты логики и баланс

```bash
godot --headless --path . -s res://tests/logic_tests.gd             # 39 тестов: бой, особенности, кампания
godot --headless --path . -s res://tests/campaign_sim.gd -- 200 7 matrix   # % побед каждого героя над каждым врагом
godot --headless --path . -s res://tests/campaign_sim.gd -- 500 7          # полные забеги ИИ за каждого героя
```

## Генераторы (из корня проекта)

| Команда | Что пересобирает |
|---|---|
| `python3 tools/gen_card_art.py` | Рамки карт по стихиям/видам, рубашка, сукно стола (`assets/cards/*.png`, нужен Pillow) |
| `python3 tools/gen_battle_scene.py` | `scenes/battle.tscn` (стол, свет, камера, аватары, HUD). Сцену можно править и в редакторе — но повторный запуск генератора перезапишет правки |
| `godot --headless --path . -s res://tools/gen_campaign_md.gd` | `CAMPAIGN.md` (после правок героев / врагов, ≈1 мин) |
