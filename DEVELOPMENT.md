# Spelljack 3D — документ разработки

## Статус (2026-11-14)

- **Кампания-рогалик**: выбор из 6 героев → 10 врагов подряд → награды; поражение выбивает героя до конца кампании. Прогресс сохраняется.
- **Бой** — правила v3 из Defold-версии (42 карты, 6 стихий, резонанс, круг, щиты с прочностью, заклинания при взятии); в кампании добавлены личные колоды, особенности героев/врагов (`traits`) и усталость с 10-го раунда.
- Классический матч (общая колода, без особенностей) остался в логике и тестах — паритет с Lua сохранён; в игре он не используется (`board.start_match()`).
- 3D: стол, карты, модели-заглушки 6 героев и 10 врагов из примитивов, экран выбора героя, экран награды, HUD.
- Не сделано: Steam, звук, настоящие 3D-модели, карта забега с развилками, удаление карт из колоды.

## Структура

```
project.godot              настройки; [spelljack] — отладочные флаги
scenes/hero_select.tscn    главная сцена: выбор героя (строится в hero_select.gd)
scenes/battle.tscn         бой: свет, камера, стол, аватары, HUD, Board (генерируется)
scenes/card.tscn           префаб карты: Body → Flip → Face / Back + Label3D
scenes/debug/model_gallery.tscn  все 16 моделей разом (в сборку не входит)
scripts/game.gd            узел /root/Game (Game.get_game): кампания, сохранение, переходы, флаги
scripts/logic/             чистая логика (без узлов сцены)
  cards_db.gd              42 карты, стихии, резонанс, эффекты
  deck.gd                  колода и сброс, экземпляры карт (uid), тасовка, put_back
  combat_math.gd           распределение урона, итог боя (лимит и «полудар» на сторону)
  spells.gd                12 эффектов заклинаний + русские описания
  round_fsm.gd             автомат раунда; личные колоды; особенности (TRAIT_KEYS); усталость
  bot_ai.gd                решения ИИ (HIT / STAND) с учётом лимита и stand_at
  heroes.gd                6 героев: колода, особенность, модель
  enemies.gd               10 врагов: HP, колода, особенность, модель
  campaign.gd              кампания: забег, награды, выбывание, сохранение в Dictionary
scripts/scene/
  hero_select.gd           экран выбора героя (плиты 2 × 3, карточка героя, итог кампании)
  battle.gd                экран боя: связывает Game.campaign, Board и HUD
  board.gd                 логика ↔ сцена: карты по зонам, ход ИИ, эффекты, награды
  card.gd                  отображение и анимации одной карты
  avatar.gd                фигура героя / врага (@tool — видна в редакторе), реакции
  models.gd                16 моделей-заглушек из примитивов
  hud.gd                   2D-интерфейс боя и награды (CanvasLayer, строится в коде)
  shake_camera.gd          камера с тряской
tests/logic_tests.gd       тесты логики (39)
tests/campaign_sim.gd      симуляция баланса кампании (ИИ за героя)
tools/gen_card_art.py      арт карт, рубашка, сукно
tools/gen_battle_scene.py  генератор scenes/battle.tscn
tools/gen_campaign_md.gd   генератор CAMPAIGN.md
assets/cards, assets/fonts (Noto Sans, OFL)
```

## Логика: API модулей

Модули подключаются `preload`, глобальных классов нет. Игроки — индексы `0` (герой / игрок, A) и `1` (враг / бот, B).

- **cards_db.gd** — `ELEMENTS`, `ELEMENT_ORDER`, `RESONANCE`, `ADVANTAGE_BONUS`, `EFFECTS`; `attack_cards()`, `defense_cards()`, `spell_cards()`, `all_cards()`, `get_by_id(id)`, `element_name(el)`.
- **deck.gd** — `Deck.new(cards, rng)`; `draw()`, `discard(card)` (возвращает базовые MT/DEF), `put_back(card)`, `reshuffle_discard()`, `size()`, `discard_size()`; статические `instance(card)`, `shuffle(arr, rng)`.
- **combat_math.gd** — `distribute_damage(damage, pierce, armor, shields)`; `resolve_combat(a, b)` → `{reason, winner, plans{a,b}, busted{a,b}}`; сторона может нести `limit` и `bust_half`.
- **spells.gd** — `describe(card)`, `apply(ctx)` → `ctx.result {text, damage, heal, fizzle, broken}`.
- **round_fsm.gd** — `RoundFSM.new({deck | decks, player_a, player_b, rng, on_event, fatigue_from})`. Игрок: `{name, hp, max_hp?, traits?}`. Поля `phase` (deal / duel / combat / cleanup / game_over), `players`, `stood`, `winner`, `event_log`; методы `hit()`, `stand()`, `update()`, `whose_turn()`, `table_stats(i)` → `{mt, atk, armor, shields, pierce, heal, resonance, limit}`, `deck_of(i)`, `discard_card(c)`, `mt_limit(i)`, `trait_of(i, key)`. События: dealt, hit, shield_up, shield_full, spell, bust, stand, turn, finishing, combat (с `fatigue`), cleanup, reshuffle, trait, cheat, phase2, death, game_over.
- **bot_ai.gd** — `context(fsm, i, rng)`, `decide(ctx)` → `{action, reason}`; пороги считаются от лимита игрока; `DECISION_DELAY = 0.6` с.
- **heroes.gd / enemies.gd** — `all()`, `get_by_id(id)` / `count()`. Запись: `{id, name, model, color, hp, deck: [id карт], traits, …}`.
- **campaign.gd** — `state` (select / battle / reward / won / lost), `fallen`, `run {hero, hp, max_hp, deck, stage, rewards}`; `start_run(id)`, `battle_opts()`, `finish_battle(won, hp)`, `roll_rewards()`, `choose_reward(i | -1)`, `new_campaign()`, `alive_heroes()`, `to_dict()` / `from_dict()`. Константы `HEAL_PART = 0.5`, `REWARD_CHOICES = 3`, `FATIGUE_FROM = 10`.

### Особенности (`traits`)

Словарь у игрока автомата; каждый ключ читается в одном месте `round_fsm.gd` (список и описание — `TRAIT_KEYS` в шапке файла). Новый герой или враг собирается из готовых ключей без кода; новый ключ — добавить в `TRAIT_KEYS`, в нужную фазу автомата и тест.

| Ключ | Где действует | У кого |
|---|---|---|
| `mt_limit`, `enemy_mt_limit` | `mt_limit(i)`: перебор, ИИ, «Ровно 21» | Морская ведьма, Дракон, Повелитель Тьмы |
| `enemy_mt_tax`, `round_shield`, `hide_card` | раздача (`_start_deal`) | Ледяная ведьма, Слизень, Иллюзионист |
| `shield_bonus_def`, `spell_discount` | `_place` (карта ложится на стол) | Рыцарь Света |
| `cheat` | `hit()` → `_try_cheat` | Шулер |
| `stand_armor` | `stand()` | Рыцарь Света |
| `element_atk`, `pierce_per_attack`, `atk_bonus`, `pierce_bonus`, `round_armor`, `blackjack_atk`, `phase2` | `table_stats(i)` | Пиромант, Ассасин, Шулер, Скелет-лучник, Каменный голем, Повелитель Тьмы |
| `resonance_always`, `resonance_min` | `resonance(i)` | Огненный элементаль, Друид |
| `bust_half_attack` | `combat_math.resolve_combat` | Пиромант |
| `lifesteal`, `regen` | после боя (`_start_combat`) | Вампир, Друид |
| `stand_at` | только ИИ (`bot_ai.decide`) | Гоблин, Каменный голем |

## Экраны и поток

```
hero_select.tscn ──В БОЙ──▶ battle.tscn ──победа──▶ награда (3 карты) ──▶ следующий враг (та же сцена)
      ▲                         │
      └──── герой пал / кампания пройдена (панель HUD → «К выбору героя») ◀──┘
```

`Game` — узел `/root/Game`, его создаёт первый экран через `Game.get_game(get_tree())` (не автозагрузка: скрипты компилируются в редакторе без настроек проекта). Держит `campaign` и сохраняет его после каждого шага. При запуске: идёт забег — экран выбора сразу переходит в бой (или к награде).

## Сцена

Мировые координаты: верх стола — `y = 0`, стол 11 × 7 м (X −5.5…5.5, Z −3.5…3.5), игрок ближе к камере (+Z).

| Зона | Где | Константы в `board.gd` |
|---|---|---|
| Стол игрока / бота (атаки, заклинания) | Z = +2.58 / −2.58, позади щитов | `TABLE_Z`, `TABLE_STEP`, `ROW_MAX_W` (дальше — внахлёст) |
| Щиты игрока / бота | Z = +0.78 / −0.78, впереди — к центру стола | `SHIELD_Z`, `SHIELD_STEP`, `SHIELD_SCALE` |
| Колода / сброс | X = 4.97, Z = −1 / +1 | `DECK_POS`, `DISCARD_POS` |
| Аватары | на дальнем бортике, X = ∓2.3, Z = −3.85, масштаб 0.8 | `HERO`, `ENEMY` в `tools/gen_battle_scene.py` |

Разметка на сукне нарисована в `gen_card_art.py → table_top()` по тем же числам — при переносе зон меняйте оба места.

**Карта** (`card.tscn`): квад 0.9 × 1.25 м лежит плашмя, на столе масштаб `CARD_SCALE = 1.3`. Тексты — `Label3D` поверх рамки (`frame_<стихия>_<вид>.png`); `set_card()` подгоняет размер шрифта под ширину. `move_to()` — перелёт дугой, `set_face()` — переворот.

**Доска** (`board.gd`) — отражение логики, как в Defold-версии: после событий автомата `_sync()` раскладывает узлы по спискам `players[i].table / shields`; новых карт нет на сцене — вылетают из колоды; исчезнувшие из логики — улетают в сброс. После боя итог виден `RESULT_PAUSE = 2.2` с, HUD всё это время показывает статы на момент боя.

**Аватары** (`avatar.gd`): `setup(model_id, title, color)` пересобирает фигуру из `models.gd` (id модели — поле `model` героя / врага). Реакции: `attack(dir)` — выпад, `hurt()` — красная вспышка, `heal()` — зелёная, `defeat()` — падение, `reset()`, `set_fallen(true)` — серая лежащая фигура на экране выбора. Для настоящей модели: в `_rebuild()` вместо `Models.build()` инстанцировать `.glb` по id — `board.gd`, `battle.gd` и экран выбора менять не придётся.

**Награда**: `board.show_rewards(ids, text)` кладёт 3 карты крупно на стол, `hud.show_rewards(точки)` ставит под ними кнопки (экранные точки — `camera.unproject_position`). Выбор → сигнал `reward_chosen(i)` → `campaign.choose_reward(i)` → следующий бой.

**Морок** (Иллюзионист): скрытая карта лежит рубашкой (`card.hidden`), HUD показывает `MT N+?` и ATK без неё; к бою автомат снимает `hidden`.

## Тесты и отладка

```bash
godot --headless --path . -s res://tests/logic_tests.gd                   # 39 тестов, ~3 с
godot --headless --path . -s res://tests/campaign_sim.gd -- 200 7 matrix   # таблица: герой × враг
godot --headless --path . -s res://tests/campaign_sim.gd -- 500 7          # полные забеги
godot --headless --path . -s res://tools/gen_campaign_md.gd               # пересобрать CAMPAIGN.md
godot --path . -- --autoplay --fresh --seed=3                             # кампания играет сама
godot --path . -- --hero=witch --stage=10                                 # сразу бой с Повелителем
godot --path . -- --fresh --shots=2,6 --shot-dir=/tmp/shots               # скриншоты и выход
```

В консоль пишутся решения ИИ (`[ai 0] hit — …`) и заклинания (`[spell] …`).

**Баланс.** Цифры подбирались по симуляции ИИ×ИИ (см. CAMPAIGN.md): ранние враги — почти гарантированные победы, последние — около половины. Наблюдения при настройке: дешёвые по MT карты сильнее, чем кажется (больше карт за раунд — больше ATK и резонанса); колоды врагов из одной-двух стихий почти всегда в двойном резонансе; жетоны-щиты не должны давать резонанс (иначе Слизень был стеной). Сейчас сильнее всех Друид и Морская ведьма, слабее — Шулер и Ассасин; трудные враги — Скелет-лучник для «щитовых» героев и Ледяная ведьма.

## Журнал

- **2026-11-26** — щиты стоят впереди (ряд у центра стола), атаки и заклинания — позади, у края игрока; разметка сукна перерисована, камера чуть выше и дальше, чтобы ближний ряд не уходил под HUD.

- **2026-11-26** — всплывающие сообщения: вместо 3D-надписей, которые накладывались, — 2D-лента на тёмных плашках (`board.float_text(text, pos, color, size, lane)`). У каждой дорожки (аватар, стол игрока, щиты, колода) своя стопка: новое сообщение встаёт под предыдущим, стопка плавно поднимается; показ 4.5 с (было ~1.2). Константы `FLOAT_*` в `board.gd`.

- **2026-11-26** — выход из боя на главный экран (кнопка «Меню» / Esc, пауза с подтверждением; таймеры доски `create_timer(t, false)` стоят на паузе); главный экран больше не перескакивает в бой — идущий забег продолжается кнопкой «ПРОДОЛЖИТЬ»; кнопка «Сбросить прогресс» (`Game.reset_progress()`).

- **2026-11-14** — рогалик: экран выбора героя (6 героев на плитах 2 × 3), кампания из 10 врагов, личные колоды, особенности героев и врагов (`traits`), усталость, награды 1 из 3 и лечение, выбывание героев, сохранение; 16 моделей-заглушек; баланс по симуляции; CAMPAIGN.md. `main.tscn` → `battle.tscn`, `main.gd` → `battle.gd`, `gen_main_scene.py` → `gen_battle_scene.py`.

- **2026-11-14** — свет приглушён (лампа 2.2 → 1.1, солнце 0.9 → 0.55, фон 0.55 → 0.4, без bloom), сукно темнее.
- **2026-11-14** — камера круче (≈60° вместо ≈43°) и ближе к столу — тексты карт читаются лучше; аватары уменьшены и стоят на дальнем бортике.
- **2026-11-14** — проект создан: перенос логики v3 из Defold (паритет по 200 seed), 3D-стол, карты, аватары-заглушки, HUD, документация.
