extends Node
## Lightweight meta-progression saved between runs.
## 本局状态由 scenes/game/game.gd 管理；此自动加载只负责跨局的
## “魂火”货币与个人最佳记录，存放于 user://。

const DEFAULT_SAVE_PATH := "user://mingyue_progress.cfg"
const SAVE_SECTION := "progress"

var embers: int = 0
var total_runs: int = 0
var victories: int = 0
var best_time: float = 0.0
var best_kills: int = 0
var _loaded: bool = false
var last_save_ok: bool = true


func _ready() -> void:
	load_progress()


func save_path() -> String:
	var override_path := OS.get_environment("MINGYUE_SAVE_PATH")
	if not override_path.is_empty():
		return override_path
	return DEFAULT_SAVE_PATH


func load_progress() -> void:
	_loaded = true
	var path := save_path()
	if not FileAccess.file_exists(path):
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		return
	embers = int(cfg.get_value(SAVE_SECTION, "embers", 0))
	total_runs = int(cfg.get_value(SAVE_SECTION, "total_runs", 0))
	victories = int(cfg.get_value(SAVE_SECTION, "victories", 0))
	best_time = float(cfg.get_value(SAVE_SECTION, "best_time", 0.0))
	best_kills = int(cfg.get_value(SAVE_SECTION, "best_kills", 0))


func save_progress() -> bool:
	if not _loaded:
		load_progress()
	var cfg := ConfigFile.new()
	cfg.set_value(SAVE_SECTION, "embers", embers)
	cfg.set_value(SAVE_SECTION, "total_runs", total_runs)
	cfg.set_value(SAVE_SECTION, "victories", victories)
	cfg.set_value(SAVE_SECTION, "best_time", best_time)
	cfg.set_value(SAVE_SECTION, "best_kills", best_kills)
	var err := cfg.save(save_path())
	last_save_ok = err == OK
	return last_save_ok


## Records a finished run and returns what changed (used by the result panel).
func record_run(run: Dictionary) -> Dictionary:
	if not _loaded:
		load_progress()
	var survived: float = float(run.get("time", 0.0))
	var kills: int = int(run.get("kills", 0))
	var victory: bool = bool(run.get("victory", false))
	var gained: int = int(round(survived * 0.5)) + kills + (120 if victory else 0)
	var result := {
		"embers_gained": gained,
		"new_best_time": survived > best_time,
		"new_best_kills": kills > best_kills,
		"previous_best_time": best_time,
	}
	embers += gained
	total_runs += 1
	if victory:
		victories += 1
	if survived > best_time:
		best_time = survived
	if kills > best_kills:
		best_kills = kills
	save_progress()
	return result


func reset_progress() -> void:
	embers = 0
	total_runs = 0
	victories = 0
	best_time = 0.0
	best_kills = 0
	save_progress()
