# Spelljack 3D — документ разработки

## Статус (2026-11-14)

- Перенесена вся логика v3 из Defold-версии: 42 карты (атака / щиты / заклинания), 6 стихий, резонанс, круг преимуществ, щиты с прочностью между раундами, заклинания при взятии, ИИ бота.
- Паритет проверен: 200 матчей ИИ×ИИ с одинаковыми seed дают в GDScript и Lua одинаковые результаты.
- 3D-сцена: стол с сукном и бортиком, карты — плоские 3D-объекты с перелётом из колоды и переворотом, две фигуры-заглушки над столом (герой и противник) с реакциями на бой, HUD поверх.
- Не сделано: Steam, звук, настоящие 3D-модели, рогалик-карта.

## Структура

```
project.godot            настройки; секция [spelljack] — отладочные флаги
scenes/main.tscn         корень: свет, камера, стол, аватары, HUD, Board (генерируется)
scenes/card.tscn         префаб карты: Body → Flip → Face / Back + Label3D
scripts/logic/           чистая логика (без узлов сцены)
  cards_db.gd            42 карты, стихии, резонанс, эффекты
  deck.gd                колода и сброс, экземпляры карт (uid), тасовка
  combat_math.gd         распределение урона, итог боя
  spells.gd              12 эффектов заклинаний + русские описания
  round_fsm.gd           автомат раунда: раздача → дуэль → бой → уборка
  bot_ai.gd              решения ИИ (HIT / STAND)
scripts/scene/
  main.gd                запуск, настройки, скриншоты для автотестов
  board.gd               связь логики и сцены: карты по зонам, ход ИИ, эффекты
  card.gd                отображение и анимации одной карты
  avatar.gd              3D-заглушка героя / противника (@tool — видна в редакторе)
  hud.gd                 2D-интерфейс (CanvasLayer), строится в коде
  shake_camera.gd        камера с тряской
tests/logic_tests.gd     тесты логики (SceneTree-скрипт)
tools/gen_card_art.py    арт карт, рубашка, сукно
tools/gen_main_scene.py  генератор scenes/main.tscn
assets/cards, assets/fonts (Noto Sans, OFL)
```

## Логика: API модулей

Модули подключаются `preload`, глобальных классов нет. Игроки — индексы `0` (игрок, A) и `1` (бот, B).

- **cards_db.gd** — `ELEMENTS`, `ELEMENT_ORDER`, `RESONANCE`, `ADVANTAGE_BONUS`, `EFFECTS`; `attack_cards()`, `defense_cards()`, `spell_cards()`, `all_cards()`, `get_by_id(id)`, `element_name(el)`.
- **deck.gd** — `Deck.new(cards, rng)`; `draw()` (null, если пусто), `discard(card)` (возвращает базовые MT/DEF), `reshuffle_discard()`, `size()`, `discard_size()`; статические `instance(card)`, `shuffle(arr, rng)`.
- **combat_math.gd** — `distribute_damage(damage, pierce, armor, shields)` → план (мимо щитов → броня → щиты по порядку → HP); `resolve_combat(a, b)` → `{reason, winner, plans{a,b}, busted{a,b}}`.
- **spells.gd** — `describe(card)` (текст на карте), `apply(ctx)` → `ctx.result {text, damage, heal, fizzle, broken}`.
- **round_fsm.gd** — `RoundFSM.new({deck, player_a, player_b, rng, on_event})`; поля `phase` (deal / duel / combat / cleanup / game_over), `players`, `stood`, `winner`, `event_log`; методы `hit()`, `stand()`, `update()` (продвигает бой и уборку), `whose_turn()`, `table_stats(i)` → `{mt, atk, armor, shields, pierce, heal, resonance}`.
- **bot_ai.gd** — `context(fsm, i, rng)`, `decide(ctx)` → `{action, reason}`; `DECISION_DELAY = 0.6` с.

## Сцена

Мировые координаты: верх стола — `y = 0`, стол 11 × 7 м (X −5.5…5.5, Z −3.5…3.5), игрок ближе к камере (+Z).

| Зона | Где | Константы в `board.gd` |
|---|---|---|
| Стол игрока / бота | Z = +0.93 / −0.93 | `TABLE_Z`, `TABLE_STEP`, `ROW_MAX_W` (дальше — внахлёст) |
| Щиты игрока / бота | Z = +2.7 / −2.7 | `SHIELD_Z`, `SHIELD_STEP`, `SHIELD_SCALE` |
| Колода / сброс | X = 4.97, Z = −1 / +1 | `DECK_POS`, `DISCARD_POS` |
| Аватары | на дальнем бортике, X = ∓2.3, Z = −3.85, масштаб 0.8 | `HERO`, `ENEMY` в `tools/gen_main_scene.py` |

Разметка на сукне нарисована в `gen_card_art.py → table_top()` по тем же числам — при переносе зон меняйте оба места.

**Карта** (`card.tscn`): квад 0.9 × 1.25 м лежит плашмя, на столе масштаб `CARD_SCALE = 1.3`. Тексты — `Label3D` поверх рамки (`frame_<стихия>_<вид>.png`); `set_card()` подгоняет размер шрифта под ширину. `move_to()` — перелёт дугой, `set_face()` — переворот.

**Доска** (`board.gd`) — отражение логики, как в Defold-версии: после событий автомата `_sync()` раскладывает узлы по спискам `players[i].table / shields`; новых карт нет на сцене — вылетают из колоды; исчезнувшие из логики — улетают в сброс. После боя итог виден `RESULT_PAUSE = 2.2` с, HUD всё это время показывает статы на момент боя.

**Аватары** (`avatar.gd`): фигуры из примитивов, строятся в `_ready()`. Реакции: `attack(dir)` — выпад, `hurt()` — красная вспышка, `heal()` — зелёная, `defeat()` — падение, `reset()`. Для настоящей модели заменить `_build_hero()` / `_build_enemy()` на инстанс `.glb`, интерфейс оставить — `board.gd` менять не придётся.

## Тесты и отладка

```bash
godot --headless --path . -s res://tests/logic_tests.gd          # 28 тестов, ~2 с
godot --path . -- --autoplay --seed=3                            # ИИ против ИИ
godot --path . -- --gallery                                      # все карты
godot --path . -- --seed=5 --shots=2,6,10 --shot-dir=/tmp/shots  # скриншоты в секунды 2/6/10 и выход
```

В консоль пишутся решения ИИ (`[ai 0] hit — …`) и заклинания (`[spell] …`).

## Журнал

- **2026-11-14** — камера круче (≈60° вместо ≈43°) и ближе к столу — тексты карт читаются лучше; аватары уменьшены и стоят на дальнем бортике.
- **2026-11-14** — проект создан: перенос логики v3 из Defold (паритет по 200 seed), 3D-стол, карты, аватары-заглушки, HUD, документация.
