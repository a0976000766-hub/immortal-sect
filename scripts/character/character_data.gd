class_name CharacterData
extends RefCounted
## 角色資料模型與隨機生成

const RACES := ["human", "demon_beast", "demon"]
const RACE_NAMES := {"human": "人族", "demon_beast": "妖族", "demon": "魔族"}
const FACTIONS := ["正派", "邪派"]
const GENDERS := ["男", "女"]
const SPIRIT_ROOTS := ["金靈根", "木靈根", "水靈根", "火靈根", "土靈根", "雷靈根", "冰靈根", "風靈根", "天靈根", "雜靈根"]
const TALENTS := ["劍心通明", "丹道奇才", "陣法天賦", "煉體奇才", "神識強大", "福緣深厚", "血脈覺醒", "心魔抗性", "悟性超群", "親和靈獸"]
const SECTS := ["青雲宗", "太虛門", "萬劍山莊", "丹霞谷", "幽冥教", "血魔宗", "天妖宮", "百花宮", "散修"]
const SURNAMES := ["李", "王", "張", "劉", "陳", "楊", "黃", "周", "吳", "徐", "林", "沈", "顧", "蘇", "葉"]
const GIVEN_M := ["長風", "子軒", "天行", "無塵", "青雲", "浩然", "劍心", "星河", "凌霄", "玄機"]
const GIVEN_F := ["清雪", "靈兒", "月華", "紫萱", "凝霜", "婉清", "夢瑤", "雪晴", "若蘭", "素心"]
const HAIR_COLORS := ["黑色", "白色", "銀色", "紅色", "藍色", "紫色", "金色"]
const OUTFITS := ["青衫道袍", "白衣劍袍", "黑袍勁裝", "紅裙霓裳", "獸皮戰甲", "魔紋長袍"]

static func aptitude_grade(v: int) -> String:
	if v >= 95: return "絕世"
	if v >= 85: return "天才"
	if v >= 70: return "優秀"
	if v >= 50: return "普通"
	return "平庸"

static func generate(rng: RandomNumberGenerator = null, race: String = "", faction: String = "") -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var gender: String = GENDERS[rng.randi_range(0, GENDERS.size() - 1)]
	var given: Array = GIVEN_M if gender == "男" else GIVEN_F
	var r: String = race if race in RACES else RACES[rng.randi_range(0, RACES.size() - 1)]
	var aptitude := rng.randi_range(20, 100)
	var talents: Array = []
	var talent_count := rng.randi_range(1, 2)
	while talents.size() < talent_count:
		var t: String = TALENTS[rng.randi_range(0, TALENTS.size() - 1)]
		if t not in talents:
			talents.append(t)
	return {
		"name": SURNAMES[rng.randi_range(0, SURNAMES.size() - 1)] + given[rng.randi_range(0, given.size() - 1)],
		"gender": gender,
		"appearance": {
			"hair_color": HAIR_COLORS[rng.randi_range(0, HAIR_COLORS.size() - 1)],
			"outfit": OUTFITS[rng.randi_range(0, OUTFITS.size() - 1)],
			"height_heads": snappedf(rng.randf_range(2.5, 3.0), 0.1),
		},
		"race": r,
		"race_name": RACE_NAMES[r],
		"faction": faction if faction in FACTIONS else FACTIONS[rng.randi_range(0, FACTIONS.size() - 1)],
		"spirit_root": SPIRIT_ROOTS[rng.randi_range(0, SPIRIT_ROOTS.size() - 1)],
		"aptitude": aptitude,
		"aptitude_grade": aptitude_grade(aptitude),
		"talents": talents,
		"sect": SECTS[rng.randi_range(0, SECTS.size() - 1)],
		"realm_index": 0,
		"realm": "凡人",
		"age_years": rng.randi_range(12, 20),
		"cultivation": 0,
		"alive": true,
		"calendar": {"year": 1, "month": 1, "day": 1, "hour": 8.0},
		"elapsed_game_hours": 0.0,
		"lifespan_bonus_years": 0.0,
		"death_records": [],
		"reincarnation_ready": false,
		"reincarnations": 0,
		"race_state": {"demonized_remaining": 0.0, "demonize_cooldown": 0.0, "backlash_remaining": 0.0},
		"inventory": {}, "materials": {}, "past_lives": [], "inherited": {}, "free_quest_claimed_deaths": 0,
	}

static func validate(c: Dictionary) -> bool:
	for key in ["name", "gender", "appearance", "race", "faction", "spirit_root", "aptitude", "talents", "sect"]:
		if not c.has(key):
			return false
	return c["race"] in RACES and c["faction"] in FACTIONS and int(c["aptitude"]) >= 0 and int(c["aptitude"]) <= 100
