class_name GameSession
extends RefCounted

# Cấu hình phiên chơi dùng chung giữa MainMenu -> MatchScene / Online 1v1 / BattleSandbox -> MatchResult.

static var match_mode: StringName = &"vs_bot" # &"vs_bot", &"online_1v1", &"sandbox"
static var player_commander: int = SimTypes.CommanderId.VAELOR
static var bot_commander: int = SimTypes.CommanderId.LYRA
static var bot_difficulty: int = SimTypes.BotDifficulty.NORMAL

static var server_address: String = "ws://127.0.0.1:9095"
static var room_code: String = "1024"
static var create_room: bool = true
static var assigned_team: int = SimTypes.Team.BLUE
static var reconnect_token: String = ""

static var last_result: Dictionary = {
	"winner_team": 0,
	"player_team": 0,
	"reason": "Phá hủy Thành Chính đối phương",
	"duration_sec": 0.0,
	"player_commander": 0,
	"blue_units_trained": 0,
	"blue_units_killed": 0,
	"blue_gold": 0,
	"blue_buildings_razed": 0,
	"red_units_trained": 0,
	"red_units_killed": 0,
	"red_gold": 0,
	"red_buildings_razed": 0,
}
