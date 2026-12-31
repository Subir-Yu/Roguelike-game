extends Node
## 触屏设备识别与按键提示的统一入口。
##
## - 桌面端（鼠标 + 键盘）：所有提示函数返回原有键盘文案，不显示虚拟按键。
## - 移动端 / 触屏设备（网页端由浏览器能力判定，原生端由 DisplayServer 判定）：
##   返回虚拟按键文案，由 game.gd / main_menu.gd 换成触控提示。
## - 可用环境变量 MINGYUE_TOUCH=1/0 强制覆盖，便于自动化测试在无触屏环境验证两套文案。

var _touch: bool = false
var _web: bool = false
var _forced: int = -1


func _ready() -> void:
	_web = OS.has_feature("web")
	_forced = _read_override()
	_touch = _detect_touch()


func _read_override() -> int:
	var v := OS.get_environment("MINGYUE_TOUCH").strip_edges().to_lower()
	if v == "1" or v == "true" or v == "yes":
		return 1
	if v == "0" or v == "false" or v == "no":
		return 0
	return -1


func _detect_touch() -> bool:
	if _forced >= 0:
		return _forced == 1
	if _web:
		# 与 web/shell.html 中 detectTouch() 保持一致：
		# 粗指针设备、移动端 UA，或「无悬停能力且支持多点触控」的纯触屏设备。
		# 带触摸屏但仍有鼠标/键盘的桌面（pointer: fine + hover: hover）保持键盘提示。
		var js := """
			(function () {
				try {
					if (typeof window.MINGYUE_IS_TOUCH === 'boolean') return window.MINGYUE_IS_TOUCH;
					if (window.matchMedia && window.matchMedia('(pointer: coarse)').matches) return true;
					if (/Android|iPhone|iPad|iPod|Mobile|HarmonyOS|OpenHarmony|Silk/i.test(navigator.userAgent || '')) return true;
					var noHover = window.matchMedia && window.matchMedia('(hover: none)').matches;
					return noHover && (navigator.maxTouchPoints || 0) > 0;
				} catch (e) { return false; }
			})()
		"""
		var result: Variant = JavaScriptBridge.eval(js, true)
		return bool(result)
	return DisplayServer.is_touchscreen_available()


func is_touch() -> bool:
	return _touch


func is_web() -> bool:
	return _web


## 网页端当前是否为竖屏（手机竖握）。非网页端恒为 false。
func is_web_portrait() -> bool:
	if not _web:
		return false
	var js := """
		(function () {
			try {
				// 网页版游戏运行在宿主页的横屏旋转帧内，竖握状态以宿主页为准。
				if (window.parent && window.parent !== window && window.parent.MingyueMobileHost) {
					return !!window.parent.MingyueMobileHost.isPortrait();
				}
				if (typeof window.MINGYUE_IS_PORTRAIT === 'boolean') return window.MINGYUE_IS_PORTRAIT;
				return window.innerHeight > window.innerWidth;
			} catch (e) { return false; }
		})()
	"""
	var result: Variant = JavaScriptBridge.eval(js, true)
	return bool(result)


func refresh() -> void:
	_touch = _detect_touch()


# ---------------------------------------------------------------- 提示文案
# 桌面端返回值与改动前的键盘提示逐字一致。

func hint_move() -> String:
	return "左侧摇杆移动" if _touch else "WASD / 方向键  移动"


func hint_ult(ult_name: String) -> String:
	return "右侧「绝技」释放 %s" % ult_name if _touch else "空格 %s" % ult_name


func hint_pause() -> String:
	return "右上「暂歇」暂停" if _touch else "ESC / P  暂停"


## 游戏内底部操作提示（桌面端保留完整原句）。
func hint_gameplay(ult_name: String) -> String:
	if _touch:
		return "左侧摇杆移动  •  右侧「绝技」%s  •  「心绪」对话  •  「暂歇」暂停" % ult_name
	return "WASD / 方向键  移动    •    空格 %s    •    E 心绪    •    ESC / P  暂停" % ult_name


## 主菜单底部提示。触屏版控制长度，避免在 496px 的底栏里溢出。
func hint_menu() -> String:
	if _touch:
		return "摇杆移动  •  自动出招  •  「绝技」放大招"
	return "WASD 移动  •  自动出招  •  空格 孤月斩  •  E 对话  •  1–3 择机缘"


## 破境三选一浮层底部提示（接在等级/福缘信息之后）。
func hint_levelup() -> String:
	return "点选一张机缘牌继续" if _touch else "W / S 选择   Enter 确认"


## 暂歇浮层底部提示。
func hint_pause_footer() -> String:
	return "点按「继续前行」返回战斗" if _touch else "WASD / 方向键 移动   •   ESC / P 继续"


## 心绪对话浮层底部提示（触屏端按钮接管，文案仅作说明）。
func hint_dialogue() -> String:
	return "点按下方按钮继续，或合上心绪" if _touch else "E / 空格 继续    •    Esc 合上心绪"


## 修行阁 / 侠客录 / 设置等浮层的关闭提示前缀。
func hint_close_overlay() -> String:
	return "点按「返回」关闭" if _touch else "按 ESC 也可关闭"
