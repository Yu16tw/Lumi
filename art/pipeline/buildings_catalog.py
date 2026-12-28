"""The 100 LUMI island buildings: single source of truth.

    python3 buildings_catalog.py          # writes app/assets/world/buildings_catalog.json

The game reads the JSON; the Blender batch renderer reads the same entries, so
what is rendered and what the game sells can never drift apart.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "app", "assets", "world", "buildings_catalog.json")

RES = {1: 512, 2: 768, 3: 1024}
CATEGORIES = {
    "cloud_homes": "雲朵小屋", "academy": "學院建築", "garden": "花園", "observatory": "觀星",
    "rest": "休憩", "lighting": "燈飾", "paths": "步道", "water": "水景",
    "creature_theme": "毛球主題", "whimsical": "奇想",
}
GLOW = {"warm": "#FFD58A", "pink": "#FFC2E0", "star": "#FFE9A8", "cool": "#CDEFFF",
        "aurora": "#B9F3E4", "moon": "#FFF0B8", "violet": "#D9C2FF"}

# id, 中文名, footprint, base_mesh, palette, accent_prop, fx_layers, frames, glow, pose, walkable, gn, params
T = {
    "cloud_homes": [
        ("cream_cloud_house", "奶油雲屋", 2, "cloud_cottage", "cream", "chimney_smoke",
         ["chimney_smoke", "window_glow", "lamp_flicker"], 12, "warm", "peek", False, "moss_flowers", {}),
        ("strawberry_cloud_cottage", "草莓雲朵小屋", 2, "house", "strawberry", "strawberry_roof",
         ["window_glow", "leaf_sway"], 12, "warm", "peek", False, "moss_flowers",
         {"body": "round", "roof": "strawberry", "accents": ["windows", "door", "flower_boxes", "ivy"]}),
        ("mint_puff_house", "薄荷泡芙屋", 2, "house", "mint", "puff_dome",
         ["window_glow", "chimney_smoke"], 12, "warm", "peek", False, "moss_flowers",
         {"body": "dome", "roof": "none", "accents": ["windows", "door", "chimney", "lanterns"]}),
        ("moonbeam_loft", "月光閣樓", 2, "house", "moon", "crescent_vane",
         ["window_glow", "vane_spin"], 12, "moon", "peek", False, "ivy_walls",
         {"body": "tall_round", "roof": "cone", "accents": ["windows", "door", "crescent_vane", "balcony"]}),
        ("teapot_house", "茶壺小屋", 2, "teapot_house", "peach", "steam_spout",
         ["chimney_smoke", "window_glow"], 12, "warm", "peek", False, "moss_flowers", {}),
        ("shell_house", "貝殼雲居", 2, "shell_house", "lavender", "pearl_lamp",
         ["window_glow", "pearl_shimmer"], 12, "pink", "peek", False, "pebble_gaps", {}),
        ("cloud_tent", "雲朵帳篷", 1, "tent", "sky", "pennant",
         ["flag_wave", "lamp_flicker"], 12, "warm", "sleep", False, "meadow", {}),
        ("twin_cloud_villa", "雙子雲別墅", 3, "twin_villa", "vanilla", "sky_bridge",
         ["chimney_smoke", "window_glow"], 12, "warm", "peek", False, "moss_flowers", {}),
        ("treehouse_nest", "樹梢雲巢", 2, "treehouse", "peach", "rope_ladder",
         ["leaf_sway", "lantern_glow"], 12, "warm", "play", False, "moss_flowers", {}),
        ("starlight_dorm", "星光宿舍", 3, "house", "lavender", "dorm_windows",
         ["window_glow", "chimney_smoke"], 12, "warm", "sleep", False, "ivy_walls",
         {"body": "long", "roof": "gable", "accents": ["windows_row", "door", "chimney", "flower_boxes", "star_finial"]}),
    ],
    "academy": [
        ("bell_tower", "學院鐘樓", 2, "house", "sky", "swing_bell",
         ["bell_swing", "clock_glow"], 12, "warm", "peek", False, "ivy_walls",
         {"body": "square_tower", "roof": "cone", "accents": ["bell", "clock", "door", "ivy"]}),
        ("library_rotunda", "圓頂圖書館", 3, "house", "cream", "book_banners",
         ["window_glow", "page_flutter"], 12, "warm", "read", False, "ivy_walls",
         {"body": "octagon", "roof": "dome", "accents": ["windows", "door", "banners", "columns", "star_finial"]}),
        ("potion_lab", "藥水實驗室", 2, "house", "mint", "bubbling_flask",
         ["potion_bubbles", "window_glow"], 12, "aurora", "interact", False, "moss_flowers",
         {"body": "square", "roof": "gable", "accents": ["windows", "door", "flask", "chimney"]}),
        ("classroom_hall", "雲端教室", 3, "house", "vanilla", "chalk_board",
         ["window_glow", "flag_wave"], 12, "warm", "read", False, "ivy_walls",
         {"body": "long", "roof": "cloud", "accents": ["windows_row", "door", "flag", "stairs"]}),
        ("spellbook_stack", "魔法書塔", 1, "book_stack", "lavender", "floating_bookmark",
         ["page_flutter", "rune_glow"], 12, "violet", "read", False, "pebble_gaps", {}),
        ("star_post_office", "星信郵局", 2, "house", "peach", "letter_chute",
         ["letter_float", "window_glow"], 12, "warm", "interact", False, "moss_flowers",
         {"body": "square", "roof": "mushroom", "accents": ["windows", "door", "mailbox", "letters"]}),
        ("crystal_lectern", "水晶講台", 1, "lectern", "sky", "crystal_orb",
         ["crystal_pulse", "page_flutter"], 12, "cool", "read", False, "pebble_gaps", {}),
        ("scroll_archive", "卷軸書庫", 2, "house", "vanilla", "scroll_racks",
         ["window_glow", "banner_wave"], 12, "warm", "read", False, "ivy_walls",
         {"body": "octagon", "roof": "onion", "accents": ["windows", "door", "banners", "scrolls"]}),
        ("music_pavilion", "音樂涼亭", 2, "pavilion", "lavender", "music_notes",
         ["note_float", "lamp_flicker"], 12, "pink", "play", False, "moss_flowers", {}),
        ("academy_gate", "學院拱門", 2, "gate_arch", "cream", "crest_banner",
         ["banner_wave", "crest_glow"], 12, "star", None, True, "ivy_walls", {}),
    ],
    "garden": [
        ("magic_greenhouse", "魔法玻璃溫室", 3, "glass_greenhouse", "mint", "fairy_lights",
         ["fairy_lights", "vine_sway", "blossom_glow", "motes"], 12, "warm", "interact", False, "meadow", {}),
        ("tulip_bed", "鬱金香花圃", 1, "flower_bed", "strawberry", "tulips",
         ["flower_sway"], 12, None, "sit", False, "meadow", {"plant": "tulip"}),
        ("rose_arch", "玫瑰花拱", 1, "flower_arch", "strawberry", "climbing_roses",
         ["flower_sway", "petal_fall"], 12, None, None, True, "ivy_walls", {}),
        ("herb_planter", "香草花槽", 1, "flower_bed", "mint", "herb_bundle",
         ["flower_sway"], 12, None, "interact", False, "meadow", {"plant": "herb"}),
        ("sunflower_patch", "向陽花田", 2, "flower_bed", "vanilla", "sunflowers",
         ["flower_sway", "motes"], 12, None, "sit", False, "meadow", {"plant": "sunflower"}),
        ("berry_bush", "莓果灌木", 1, "tree", "strawberry", "berries",
         ["leaf_sway"], 12, None, "interact", False, "meadow", {"kind": "berry"}),
        ("topiary_puff", "雲朵造型樹", 1, "tree", "mint", "topiary",
         ["leaf_sway"], 12, None, None, False, "meadow", {"kind": "topiary"}),
        ("blossom_tree", "粉櫻樹", 2, "tree", "strawberry", "petals",
         ["leaf_sway", "petal_fall"], 12, None, "sleep", False, "meadow", {"kind": "blossom"}),
        ("vegetable_garden", "小菜園", 2, "flower_bed", "peach", "veggie_rows",
         ["flower_sway", "scarecrow_wave"], 12, None, "interact", False, "meadow", {"plant": "veggie"}),
        ("hanging_planter", "吊籃花架", 1, "planter_stand", "lavender", "hanging_baskets",
         ["basket_swing"], 12, None, None, False, "moss_flowers", {}),
    ],
    "observatory": [
        ("star_observatory", "星象台", 3, "observatory", "moon", "big_telescope",
         ["telescope_turn", "dome_glow", "star_twinkle"], 12, "star", "interact", False, "pebble_gaps", {}),
        ("telescope_deck", "望遠鏡平台", 2, "telescope_deck", "sky", "brass_telescope",
         ["telescope_turn", "lamp_flicker"], 12, "warm", "interact", False, "pebble_gaps", {}),
        ("orrery", "行星儀", 2, "orrery", "vanilla", "planet_rings",
         ["orbit_spin", "planet_glow"], 16, "star", None, False, "pebble_gaps", {}),
        ("moon_dial", "月晷", 1, "dial", "moon", "crescent_gnomon",
         ["rune_glow"], 12, "moon", None, False, "pebble_gaps", {"kind": "moon"}),
        ("comet_vane", "彗星風向儀", 1, "vane", "sky", "comet_tail",
         ["vane_spin", "tail_glow"], 16, "cool", None, False, "meadow", {}),
        ("constellation_globe", "星座天球", 1, "globe", "moon", "armillary",
         ["orbit_spin", "star_twinkle"], 16, "star", None, False, "pebble_gaps", {}),
        ("star_hourglass", "星砂沙漏", 1, "hourglass", "lavender", "star_sand",
         ["sand_flow", "star_twinkle"], 12, "star", None, False, "pebble_gaps", {}),
        ("aurora_tower", "極光塔", 2, "house", "moon", "aurora_ribbons",
         ["aurora_wave", "window_glow"], 16, "aurora", "peek", False, "ivy_walls",
         {"body": "tall_round", "roof": "onion", "accents": ["windows", "door", "aurora", "star_finial"]}),
        ("planetarium_dome", "天象館", 3, "house", "sky", "star_dome",
         ["dome_glow", "star_twinkle"], 12, "star", "read", False, "pebble_gaps",
         {"body": "octagon", "roof": "starry_dome", "accents": ["door", "columns", "windows"]}),
        ("meteor_catcher", "流星捕手", 2, "meteor_net", "lavender", "star_net",
         ["net_sway", "star_twinkle"], 12, "star", "play", False, "meadow", {}),
    ],
    "rest": [
        ("cloud_bench", "雲朵長椅", 1, "bench", "cream", "cloud_cushion",
         ["cushion_breathe"], 12, None, "sit", False, "moss_flowers", {"kind": "cloud"}),
        ("tea_gazebo", "下午茶涼亭", 2, "pavilion", "peach", "tea_set",
         ["chimney_smoke", "lamp_flicker"], 12, "warm", "sit", False, "moss_flowers", {"kind": "tea"}),
        ("hammock_tree", "吊床雙樹", 2, "hammock", "mint", "striped_hammock",
         ["hammock_swing", "leaf_sway"], 12, None, "sleep", False, "meadow", {}),
        ("picnic_blanket", "野餐墊", 1, "picnic", "strawberry", "basket",
         ["cloth_ripple"], 12, None, "sit", True, "meadow", {}),
        ("swing_seat", "雲朵鞦韆", 1, "swing", "sky", "rope_swing",
         ["swing"], 12, None, "play", False, "meadow", {}),
        ("reading_nook", "閱讀角落", 1, "bench", "lavender", "book_pile",
         ["lamp_flicker", "page_flutter"], 12, "warm", "read", False, "moss_flowers", {"kind": "nook"}),
        ("hot_spring", "雲霧溫泉", 2, "hot_spring", "lavender", "steam",
         ["steam_rise", "water_ripple", "lamp_flicker"], 16, "warm", "sleep", False, "pebble_gaps", {}),
        ("nap_pod", "午睡繭", 1, "nap_pod", "moon", "cocoon",
         ["pod_sway", "lamp_flicker"], 12, "moon", "sleep", False, "meadow", {}),
        ("cafe_cart", "甜點餐車", 2, "cart", "strawberry", "parasol",
         ["parasol_spin", "lamp_flicker"], 12, "warm", "interact", False, "moss_flowers", {}),
        ("hearth_firepit", "營火圈", 1, "firepit", "peach", "flames",
         ["flame_flicker", "motes"], 12, "warm", "sit", False, "pebble_gaps", {}),
    ],
    "lighting": [
        ("moon_lamp", "月亮路燈", 1, "lamp", "moon", "crescent_lamp",
         ["lamp_flicker"], 12, "moon", None, False, "moss_flowers", {"head": "crescent"}),
        ("star_lantern", "星星提燈", 1, "lamp", "vanilla", "star_lamp",
         ["lamp_flicker", "lamp_sway"], 12, "star", None, False, "moss_flowers", {"head": "star"}),
        ("glowmote_jar", "光點瓶燈", 1, "lamp", "mint", "glow_jar",
         ["motes", "lamp_flicker"], 12, "aurora", None, False, "meadow", {"head": "jar"}),
        ("crystal_lamp", "水晶燈柱", 1, "lamp", "sky", "crystal_head",
         ["crystal_pulse"], 12, "cool", None, False, "pebble_gaps", {"head": "crystal"}),
        ("string_light_arch", "燈串拱門", 1, "light_arch", "cream", "bulb_string",
         ["fairy_lights"], 12, "warm", None, True, "ivy_walls", {}),
        ("mushroom_lamp", "蘑菇燈", 1, "lamp", "strawberry", "mushroom_head",
         ["lamp_flicker"], 12, "pink", None, False, "meadow", {"head": "mushroom"}),
        ("candle_cluster", "燭光台", 1, "candles", "vanilla", "candles",
         ["flame_flicker"], 12, "warm", None, False, "pebble_gaps", {}),
        ("paper_lantern_post", "紙燈籠柱", 1, "lamp", "peach", "paper_lanterns",
         ["lamp_sway", "lamp_flicker"], 12, "warm", None, False, "moss_flowers", {"head": "paper"}),
        ("mini_lighthouse", "迷你燈塔", 2, "lighthouse", "sky", "beam",
         ["beam_spin", "window_glow"], 16, "warm", "peek", False, "pebble_gaps", {}),
        ("aurora_orb", "極光球燈", 1, "lamp", "moon", "aurora_orb",
         ["aurora_wave", "lamp_flicker"], 16, "aurora", None, False, "meadow", {"head": "orb"}),
    ],
    "paths": [
        ("stepping_stones", "踏腳石", 1, "path_tile", "cream", "round_stones",
         ["moss_breathe"], 12, None, None, True, "pebble_gaps", {"kind": "stones"}),
        ("cobble_path", "鵝卵石路", 1, "path_tile", "lavender", "cobbles",
         ["moss_breathe"], 12, None, None, True, "pebble_gaps", {"kind": "cobble"}),
        ("cloud_bridge", "雲朵拱橋", 2, "bridge", "cream", "cloud_rails",
         ["cloud_drift"], 12, None, None, True, "moss_flowers", {}),
        ("petal_path", "花瓣小徑", 1, "path_tile", "strawberry", "petals",
         ["petal_fall"], 12, None, None, True, "meadow", {"kind": "petal"}),
        ("wooden_boardwalk", "木棧道", 1, "path_tile", "peach", "planks",
         ["moss_breathe"], 12, None, None, True, "pebble_gaps", {"kind": "planks"}),
        ("star_tile", "星星地磚", 1, "path_tile", "vanilla", "star_inlay",
         ["star_twinkle"], 12, "star", None, True, "pebble_gaps", {"kind": "star"}),
        ("moss_steps", "苔蘚階梯", 1, "path_tile", "mint", "moss_steps",
         ["moss_breathe"], 12, None, None, True, "moss_flowers", {"kind": "steps"}),
        ("crystal_path", "水晶步道", 1, "path_tile", "sky", "crystals",
         ["crystal_pulse"], 12, "cool", None, True, "pebble_gaps", {"kind": "crystal"}),
        ("cloud_signpost", "雲路指標", 1, "signpost", "cream", "arrow_signs",
         ["sign_sway"], 12, None, None, False, "meadow", {}),
        ("garden_gate", "花園小門", 1, "garden_gate", "mint", "picket_gate",
         ["gate_swing", "flower_sway"], 12, None, None, True, "ivy_walls", {}),
    ],
    "water": [
        ("starry_fountain", "星露噴泉", 2, "star_fountain", "lavender", "crown_star",
         ["water_ripple", "water_flow", "water_stars", "motes"], 16, "star", "splash", False, "pebble_gaps", {}),
        ("lily_pond", "睡蓮池", 2, "pond", "mint", "lily_pads",
         ["water_ripple", "lily_glow"], 16, "pink", "splash", False, "meadow", {"kind": "lily"}),
        ("waterfall_rock", "小瀑布岩", 2, "waterfall", "sky", "cascade",
         ["water_flow", "water_ripple", "mist_rise"], 16, None, "splash", False, "moss_flowers", {}),
        ("dew_basin", "晨露水盆", 1, "basin", "sky", "dew_drops",
         ["water_ripple", "star_twinkle"], 16, "cool", "splash", False, "pebble_gaps", {}),
        ("cloud_pond", "雲霧池", 2, "pond", "lavender", "mist_clouds",
         ["water_ripple", "cloud_drift"], 16, None, "splash", False, "meadow", {"kind": "mist"}),
        ("water_wheel", "水車小屋", 2, "water_wheel", "peach", "wheel",
         ["wheel_spin", "water_flow"], 16, "warm", "peek", False, "moss_flowers", {}),
        ("rain_cloud_planter", "雨雲花盆", 1, "rain_planter", "sky", "rain_cloud",
         ["rain_fall", "cloud_drift"], 12, None, None, False, "meadow", {}),
        ("bubble_spring", "泡泡泉", 1, "basin", "strawberry", "bubbles",
         ["bubble_rise", "water_ripple"], 16, "pink", "splash", False, "pebble_gaps", {"kind": "bubble"}),
        ("brook_bridge", "小溪木橋", 2, "brook_bridge", "peach", "brook",
         ["water_flow", "water_ripple"], 16, None, None, True, "moss_flowers", {}),
        ("wishing_well", "許願井", 1, "well", "lavender", "wish_stars",
         ["star_twinkle", "bucket_sway"], 12, "star", "interact", False, "ivy_walls", {}),
    ],
    "creature_theme": [
        ("puff_strawberry_cushion", "桃莉絲草莓坐墊", 1, "cushion", "strawberry", "strawberry_cushion",
         ["cushion_breathe"], 12, None, "sit", False, "meadow", {"kind": "strawberry"}),
        ("stella_bell_perch", "米露露鐘架", 1, "perch", "sky", "star_bell",
         ["bell_swing", "star_twinkle"], 12, "star", "sit", False, "pebble_gaps", {}),
        ("luna_moon_cradle", "尤莉安月牙搖籃", 2, "moon_cradle", "moon", "crescent_cradle",
         ["cradle_rock", "star_twinkle"], 12, "moon", "sleep", False, "meadow", {}),
        ("mushie_toadstool_ring", "帕菲蘑菇圈", 2, "toadstool_ring", "strawberry", "toadstools",
         ["spore_glow", "motes"], 12, "pink", "sit", False, "meadow", {}),
        ("fluff_sewing_hut", "諾亞斗篷屋", 2, "house", "strawberry", "yarn_spools",
         ["window_glow", "yarn_spin"], 12, "warm", "interact", False, "moss_flowers",
         {"body": "round", "roof": "hood", "accents": ["windows", "door", "yarn", "flower_boxes"]}),
        ("misty_dew_shrine", "奇奇洛晨露神龕", 2, "dew_shrine", "lavender", "giant_dewdrop",
         ["crystal_pulse", "mist_rise", "motes"], 16, "aurora", "interact", False, "pebble_gaps", {}),
        ("puff_slide_hill", "露米婭滾滾草坡", 2, "slide_hill", "strawberry", "grass_slide",
         ["flower_sway", "flag_wave"], 12, None, "play", False, "meadow", {}),
        ("stella_star_tower", "菲歐娜數星小塔", 1, "mini_tower", "sky", "star_counter",
         ["star_twinkle", "window_glow"], 12, "star", "peek", False, "ivy_walls", {}),
        ("luna_sleepy_lantern", "妮夢睡眠燈", 1, "lamp", "moon", "sleep_lantern",
         ["lamp_flicker", "lamp_sway"], 12, "moon", "sleep", False, "meadow", {"head": "moon_lantern"}),
        ("friendship_plaza", "毛球廣場", 3, "plaza", "cream", "six_pillars",
         ["star_twinkle", "flag_wave", "motes"], 12, "star", "play", True, "pebble_gaps", {}),
    ],
    "whimsical": [
        ("floating_teacups", "漂浮茶杯", 1, "teacups", "peach", "teacup_trio",
         ["float_bob", "chimney_smoke"], 12, None, "sit", False, "meadow", {}),
        ("giant_book_arch", "巨書拱門", 2, "book_arch", "lavender", "open_book",
         ["page_flutter", "rune_glow"], 12, "violet", None, True, "ivy_walls", {}),
        ("candyfloss_tree", "棉花糖樹", 2, "tree", "strawberry", "candyfloss",
         ["leaf_sway", "motes"], 12, None, "sleep", False, "meadow", {"kind": "candy"}),
        ("clockwork_windmill", "發條風車", 2, "windmill", "vanilla", "sails",
         ["sail_spin", "window_glow"], 16, "warm", "peek", False, "moss_flowers", {}),
        ("rainbow_slide", "彩虹溜滑梯", 2, "rainbow_slide", "sky", "rainbow",
         ["motes", "flag_wave"], 12, None, "play", False, "meadow", {}),
        ("bubble_machine", "泡泡機", 1, "bubble_machine", "mint", "bubble_wand",
         ["bubble_rise", "gear_spin"], 12, None, "play", False, "pebble_gaps", {}),
        ("hot_air_balloon", "熱氣球站", 3, "balloon_dock", "peach", "balloon",
         ["balloon_bob", "flame_flicker"], 12, "warm", "interact", False, "moss_flowers", {}),
        ("music_box", "音樂盒", 1, "music_box", "lavender", "dancer_star",
         ["orbit_spin", "note_float"], 16, "star", None, False, "pebble_gaps", {}),
        ("dream_carousel", "夢之旋轉木馬", 3, "carousel", "strawberry", "cloud_seats",
         ["orbit_spin", "lamp_flicker"], 16, "warm", "play", False, "pebble_gaps", {}),
        ("kite_stand", "風箏架", 1, "kite_stand", "sky", "star_kite",
         ["kite_flutter"], 12, None, None, False, "meadow", {}),
    ],
}

# twelve theme series: every building belongs to exactly one
THEMES = {
    "academy": ("雲端學院",
        "bell_tower classroom_hall academy_gate star_post_office crystal_lectern starlight_dorm cloud_signpost library_rotunda"),
    "cloud_village": ("雲朵村落",
        "cream_cloud_house mint_puff_house shell_house cloud_tent twin_cloud_villa cloud_bench cloud_bridge teapot_house rain_cloud_planter stepping_stones cobble_path dew_basin topiary_puff"),
    "spring": ("四季・春花野餐",
        "strawberry_cloud_cottage tulip_bed rose_arch blossom_tree picnic_blanket petal_path berry_bush garden_gate magic_greenhouse puff_strawberry_cushion hanging_planter tea_gazebo"),
    "summer": ("四季・夏日晴空",
        "sunflower_patch hammock_tree wooden_boardwalk mini_lighthouse lily_pond kite_stand swing_seat brook_bridge herb_planter vegetable_garden waterfall_rock"),
    "autumn": ("四季・秋日書香",
        "scroll_archive spellbook_stack reading_nook giant_book_arch hearth_firepit candle_cluster treehouse_nest"),
    "winter": ("四季・冬季雪境",
        "crystal_path crystal_lamp aurora_orb"),
    "stargazing": ("星辰觀測",
        "star_observatory telescope_deck orrery moon_dial comet_vane constellation_globe star_hourglass planetarium_dome meteor_catcher star_tile star_lantern stella_star_tower aurora_tower"),
    "secret": ("奇幻秘境",
        "mushroom_lamp moss_steps mushie_toadstool_ring misty_dew_shrine glowmote_jar wishing_well cloud_pond"),
    "workshop": ("星軌工坊",
        "potion_lab clockwork_windmill water_wheel fluff_sewing_hut"),
    "funfair": ("夢幻遊園地",
        "dream_carousel rainbow_slide hot_air_balloon bubble_machine candyfloss_tree floating_teacups puff_slide_hill music_box cafe_cart"),
    "moon_spring": ("月夜溫泉",
        "hot_spring moonbeam_loft moon_lamp luna_moon_cradle luna_sleepy_lantern nap_pod bubble_spring paper_lantern_post"),
    "festival": ("節慶典藏",
        "string_light_arch starry_fountain stella_bell_perch friendship_plaza music_pavilion"),
}


# zone rewards: outer ring grants one theme building, corner secret zones a rare one
ZONE_GRANTS = {
    "zone_1_2": "tea_gazebo", "zone_1_3": "lily_pond", "zone_2_1": "bell_tower",
    "zone_3_1": "blossom_tree", "zone_4_2": "telescope_deck", "zone_4_3": "hot_spring",
    "zone_2_4": "music_pavilion", "zone_3_4": "clockwork_windmill",
    # new games begin at the south coast, where these two places are open already;
    # they receive the same buildings in the middle of the island
    "zone_2_3": "music_pavilion", "zone_3_3": "clockwork_windmill",
    "zone_1_1": "treehouse_nest",        # 晨霧林間
    "zone_1_4": "misty_dew_shrine",      # 晨露秘境
    "zone_4_1": "star_observatory",      # 星願高台
    "zone_4_4": "aurora_tower",          # 極光花園
}


def cost(n, cat, fx):
    base = {1: 18, 2: 45, 3: 90}[n]
    if cat in ("paths",):
        base = 8
    return base + 4 * max(0, len(fx) - 1)


def entries():
    out = []
    for cat, rows in T.items():
        assert len(rows) == 10, cat
        for (bid, zh, n, mesh, palv, accent, fx, frames, glow, pose, walk, gn, params) in rows:
            unlock = next((z for z, b in ZONE_GRANTS.items() if b == bid), "starter")
            out.append(dict(
                id=bid, name_zh=zh, category=cat, category_zh=CATEGORIES[cat],
                footprint_w=n, footprint_h=n, resolution_px=RES[n],
                starlight_cost=cost(n, cat, fx), unlock_zone=unlock,
                base_mesh=mesh, geo_nodes_preset=gn, palette_variant=palv, accent_prop=accent,
                frame_count=frames, fps=16 if frames == 16 else 12,
                has_emissive=glow is not None, emissive_color=GLOW.get(glow) if glow else None,
                fx_layers=fx, supports_interaction=pose is not None, interaction_pose=pose,
                is_walkable=walk, theme_series=next(t for t, (_, ids) in THEMES.items() if bid in ids.split()),
                params=params,
            ))
    ids = [e["id"] for e in out]
    assert len(ids) == 100 and len(set(ids)) == 100, (len(ids), len(set(ids)))
    for z, b in ZONE_GRANTS.items():
        assert b in ids, b
    themed = [i for _, v in THEMES.values() for i in v.split()]
    assert sorted(themed) == sorted(ids), "every building needs exactly one theme"
    return out


def by_id():
    return {e["id"]: e for e in entries()}


if __name__ == "__main__":
    data = dict(format="lumi-buildings", version=1, count=100,
                categories=CATEGORIES, themes={k: v[0] for k, v in THEMES.items()}, zone_grants=ZONE_GRANTS, buildings=entries())
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    print("wrote", os.path.relpath(OUT), len(data["buildings"]), "buildings", file=sys.stderr)
