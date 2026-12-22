"""LUMI v1.3.0 audio pack: the 62 files, who makes them, and the generation prompts.

(path, kind, min_s, max_s, tool, prompt or source note)
kind: bgm | amb (stereo loops), sfx | notif (mono one-shots)
"""
CC, VA, SW = "Creative Claw", "VidAssets", "SoundWeaver"
NEG = " Soft rounded attack, warm, cozy fantasy. No speech, no harsh high beeps, no 8-bit, no drums."
B = "assets/audio/"

ROWS = [
    (B + "bgm/bgm_dawn.ogg", "bgm", 90, 120, CC, "Instrumental, no vocals. Gentle dawn over a sea of clouds at a cozy magic academy. Breathy soft flute melody over fingerpicked nylon guitar arpeggios, sparse harp and light glass wind chimes, warm soft reverb. G major, 72 BPM, tender, cool morning air slowly warming. No drums, no build-up, steady dynamics, seamless looping background music."),
    (B + "bgm/bgm_day.ogg", "bgm", 120, 150, CC, "Instrumental, no vocals. Sunny leisurely stroll through a fluffy academy in the clouds. Bright round kalimba melody, playful pizzicato strings, soft marimba, light felt piano. C major, 92 BPM, warm, relaxed, smiling. No drum kit, no bass drop, steady dynamics, seamless looping background music."),
    (B + "bgm/bgm_dusk.ogg", "bgm", 90, 120, CC, "Instrumental, no vocals. Golden sunset, soft nostalgia. Slow intimate felt piano with long warm cello tones and a very quiet harp. D major with gentle major seventh chords, 62 BPM, tender and calm, never sad or tense. No drums, steady dynamics, seamless looping background music."),
    (B + "bgm/bgm_night.ogg", "bgm", 120, 150, CC, "Instrumental, no vocals. Quiet starry-night lullaby for falling asleep. Delicate celesta and music box, extremely soft warm ambient pad, plenty of silence between notes. F major, 56 BPM, very quiet, dreamy and safe. No drums, no swells, steady dynamics, seamless looping background music."),

    (B + "ambience/amb_sky_breeze.ogg", "amb", 40, 90, VA, "Ambience Nature - Wind Forest Leaves"),
    (B + "ambience/amb_water_fountain.ogg", "amb", 30, 90, VA, "Ambience - Village Night Fountain"),
    (B + "ambience/amb_garden_windchime.ogg", "amb", 40, 90, VA, "Ambience Nature - Rural Indiana Birds Chirp + Wind Forest Leaves; search: glass wind chimes soft, bamboo chimes"),
    (B + "ambience/amb_night_meadow.ogg", "amb", 40, 90, VA, "Ambience Nature - Twighlight Gentle Crickets Wind"),
    (B + "ambience/amb_cloud_mist.ogg", "amb", 40, 90, VA, "Ambience Nature - Wind Forest Leaves (low band)"),
]

_C = {
    "fluff": ("Squeezing a very soft cotton cushion, muffled airy puff, then a tiny soft nasal creature hum",
              "Tiny fluffy cloud creature, two happy soft rising nasal hums with airy cotton puffs",
              "Tiny fluffy creature small surprised soft 'mmh' inhale with a cotton puff, rising",
              "Tiny fluffy creature sleepy slow yawn, muffled soft breath falling away"),
    "puff": ("Springy marshmallow squish, one round bubbly 'boop' pop",
             "Bouncy marshmallow bubble pops, three quick rising, with a tiny bright giggle-like chirp",
             "Single springy bubble stretch and pop, pitch sliding up, cute surprise",
             "Slow soft deflating marshmallow squish with one lazy low bubble pop"),
    "luna": ("Very soft short cat purr with a low warm glass chime overtone",
             "Gentle purr swelling up with two low warm glass chime notes, content",
             "Soft tiny cat-like trill, rising, with one low glass chime",
             "Slow fading sleepy purr with a very low glass chime harmonic"),
    "stella": ("Short soft celesta glissando up, three light notes, with a feathery wing flutter",
               "Joyful quick celesta glissando up and light fluttering tiny wings, sparkling but gentle",
               "Quick light wing flutter with one bright soft celesta note sliding up",
               "Slow descending soft celesta three notes with wings folding quietly"),
    "mushie": ("Warm wooden temple block and marimba, two soft 'tok tok' taps, tiny leaf rustle",
               "Playful marimba, four warm bouncy rising notes with a small leaf rustle",
               "One warm marimba note bending up with a quick leaf rustle",
               "Two slow low soft marimba notes falling, with a leaf settling"),
    "misty": ("Single ethereal water drop with soft airy bubbles dissolving",
              "Three airy rising water drops with bubbles dissolving into a soft breeze",
              "One quick upward water bubble with a soft breath of wind",
              "One slow low water drop with long misty breath fading out"),
}
_D = {"pet": (0.3, 1.0), "happy": (0.4, 1.2), "pickup": (0.3, 0.8), "sleep": (0.6, 1.2)}
for _c, _p in _C.items():
    for (_k, (_a, _b)), _t in zip(_D.items(), _p):
        ROWS.append((f"{B}creatures/{_c}_{_k}.ogg", "sfx", _a, _b, CC, _t + "." + NEG))
ROWS.append((B + "creatures/sfx_creature_greet.ogg", "sfx", 0.3, 1.2, CC,
             "Two tiny round bells greeting each other, two friendly notes a major third apart." + NEG))

_I = [
    ("build_select", 0.2, 0.6, VA, "Wood - Wooden Block Hit Quick Equip; search: wooden block pick up, wood toy"),
    ("build_place", 0.3, 1.2, CC, "Round soft 'thump-puff' of a plush object landing on a cloud, then a fine quiet starlight sparkle tail"),
    ("build_invalid", 0.2, 0.8, CC, "Two low muffled wooden knocks, soft and kind, gently saying no"),
    ("build_flip", 0.2, 0.6, VA, "Paper - Book Page Turn + Wind Forest Leaves"),
    ("build_recall", 0.4, 1.4, CC, "Soft upward airy inhale glide gathering in, ending on one music box note"),
    ("zone_unlock", 2.0, 3.0, CC, "Clouds parting with a soft wind, warm harp arpeggio rising, then small star bells twinkling"),
    ("feed_toss", 0.3, 1.0, CC, "Light small toss, gentle airy arc whoosh ending in one tiny soft bell ting"),
    ("feed_eat", 0.4, 1.4, CC, "Cute tiny soft cookie crunch and nibbling, two bites, small sparkle at the end"),
    ("camera_focus", 0.4, 1.5, VA, "Ambience Nature - Wind Forest Leaves (short pass-by)"),
    ("building_tap", 0.2, 0.6, CC, "One soft cork and crystal tap, bouncy and round, short"),
]
_U = [
    ("ui_tap", 0.1, 0.4, SW, "click-soft-tap"),
    ("ui_open_sheet", 0.2, 0.8, VA, "Paper - Book Page Turn (slowed, softened)"),
    ("ui_close_sheet", 0.15, 0.7, VA, "Paper - Book Page Turn (reversed, softened)"),
    ("ui_toggle", 0.1, 0.4, SW, "toggle-switch-off"),
    ("notice_complete", 0.6, 1.8, CC, "Warm rising three-note major chord on kalimba and celesta, fine starlight sparkle tail"),
    ("notice_snooze", 0.5, 1.6, CC, "Two gentle falling lullaby notes on a music box, kind and unhurried"),
    ("notice_skip", 0.15, 0.8, VA, "Paper - Book Page Turn (faded, distant)"),
    ("med_taken", 0.4, 1.6, CC, "Small glass bottle gentle clink, then two reassuring warm celesta notes; base layer VidAssets: Glass - Glass Bottle Tap"),
    ("med_low_stock", 0.4, 1.4, CC, "Two mild mid-range marimba notes, a calm friendly reminder, not alarming"),
    ("starlight_gain", 0.4, 1.4, CC, "Quick run of tiny clear soft celesta grains rising like collecting stardust"),
    ("achievement_unlock", 1.5, 2.0, CC, "Short glowing harp flourish with star bells, soft and proud, resolving warmly"),
    ("note_open_page", 0.15, 0.8, VA, "Paper - Book Page Turn"),
    ("note_save_pin", 0.1, 0.5, VA, "search: thumbtack, pushpin, cork board, quill pen; candidate: Objects - Balsa Hit Wood"),
]
for _d, _l in (("island", _I), ("ui", _U)):
    for _n, _a, _b, _t, _p in _l:
        ROWS.append((f"{B}{_d}/sfx_{_n}.ogg", "sfx", _a, _b, _t, _p + ("." + NEG if _t == CC else "")))
for _n, _p in (("starbell", "Three gentle star bell notes rising, soft and clear"),
               ("musicbox", "Four-note warm music box melody, simple and kind"),
               ("waterdrop", "Ethereal water-drop harp, three soft tuned drops with airy reverb"),
               ("cloud_chime", "One soft breathy flute note with light bamboo and glass wind chimes"),
               ("warm_chord", "Warm felt piano major seventh chord, softly rolled")):
    ROWS.append((f"android_raw/notif_{_n}.ogg", "notif", 0.8, 2.5, CC, "Notification: " + _p + "." + NEG))
assert len(ROWS) == 62 and len({r[0] for r in ROWS}) == 62
assert all(len(r[5]) <= 450 for r in ROWS if r[1] != "bgm" and r[4] == CC)
