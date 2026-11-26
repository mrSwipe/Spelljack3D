## Экран боя кампании: стол, аватары героя и врага, HUD.
## Берёт состояние из Game.campaign: идёт бой — начинает его; ждёт награду —
## показывает 3 карты. После боя — награда и следующий враг, либо итоговая
## панель (герой пал / кампания пройдена) и возврат к выбору героя.
extends Node3D

const Enemies := preload("res://scripts/logic/enemies.gd")
const CardsDB := preload("res://scripts/logic/cards_db.gd")
const GameScript := preload("res://scripts/game.gd")

var game   ## узел Game (game.gd)

@onready var board = $Board
@onready var hud = $HUD
@onready var hero_avatar = $Hero
@onready var enemy_avatar = $Enemy

func _ready() -> void:
	game = GameScript.get_game(get_tree())
	board.autoplay = game.autoplay
	board.battle_over.connect(_on_battle_over)
	board.reward_chosen.connect(_on_reward_chosen)
	hud.result_pressed.connect(func(): game.goto_select())
	hud.menu_pressed.connect(_on_menu)
	if game.gallery:
		board.show_gallery()
		return
	var c = game.campaign
	if c.run == null:   # нет забега (например, сохранение повреждено)
		game.goto_select.call_deferred()
		return
	var h: Dictionary = c.hero()
	hero_avatar.setup(h.model, h.name, h.color)
	if c.state == "reward":
		_show_rewards()
	else:
		_start_battle()

## Выход на главный экран посреди забега. Прогресс (HP до боя, колода, этап)
## уже сохранён после прошлого боя; текущий бой при возвращении начнётся заново.
func _on_menu() -> void:
	game.save_game()
	game.goto_select()

func _start_battle() -> void:
	var c = game.campaign
	var h: Dictionary = c.hero()
	var e: Dictionary = c.enemy()
	enemy_avatar.setup(e.model, e.name, e.color)
	var stage := "Бой %d/%d" % [c.run.stage + 1, Enemies.count()]
	board.start_battle(c.battle_opts(), {
		"traits": ["%s: %s" % [h.trait_name, h.trait_text], "%s · %s" % [stage, e.trait_text]],
	})

func _on_battle_over(won: bool, hero_hp: int) -> void:
	var c = game.campaign
	var h: Dictionary = c.hero()
	var stage: int = c.run.stage
	c.finish_battle(won, hero_hp)
	game.save_game()
	match c.state:
		"reward":
			_show_rewards()
			return
		"won":
			hud.show_result("Кампания пройдена!",
				"%s одолел всех %d врагов, включая Повелителя Тьмы." % [h.name, Enemies.count()],
				"К выбору героя")
		"select", "lost":
			var text := "%s пал в бою %d из %d (%s) и выбывает до конца кампании." % [
				h.name, stage + 1, Enemies.count(), Enemies.all()[stage].name]
			if c.state == "lost":
				text += "\nВсе герои пали — кампания проиграна."
			else:
				text += "\nВ строю ещё %d — выберите следующего." % c.alive_heroes().size()
			hud.show_result("Герой пал", text, "К выбору героя")
	if game.autoplay:
		await get_tree().create_timer(2.5, false).timeout
		game.goto_select()

func _show_rewards() -> void:
	var c = game.campaign
	var e: Dictionary = c.enemy()
	enemy_avatar.setup(e.model, e.name, e.color)
	var text := "Победа! HP героя: %d / %d (лечение +%d%%).\nВозьмите карту в колоду. Следующий враг — %s (бой %d/%d): %s" % [
		c.run.hp, c.run.max_hp, int(c.HEAL_PART * 100), e.name, c.run.stage + 1, Enemies.count(), e.trait_text]
	board.show_rewards(c.run.rewards, text)
	if game.autoplay:
		await get_tree().create_timer(2.0, false).timeout
		board._on_reward_pressed(0)

func _on_reward_chosen(index: int) -> void:
	game.campaign.choose_reward(index)
	game.save_game()
	_start_battle()
