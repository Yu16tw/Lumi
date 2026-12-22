"""LUMI colour system.

All colours are authored as sRGB hex (what designers see) and converted to
linear values for Blender. Keep every colour used by the pipeline in this file
so the palette stays the single source of truth.
"""


def srgb_to_linear(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lin(h, a=1.0):
    """Hex -> linear RGBA tuple for Blender sockets."""
    r, g, b = hex_to_rgb(h)
    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), a)


def lin3(h):
    return lin(h)[:3]


def mix_hex(a, b, t):
    ra, rb = hex_to_rgb(a), hex_to_rgb(b)
    return "#%02X%02X%02X" % tuple(round(x + (y - x) * t) for x, y in zip(ra, rb))


# --- Core brand palette (from the LUMI brief) --------------------------------
CREAM = "#FFF4E8"
LAVENDER = "#D9C9F2"
PINK = "#F4D7E5"
BLUE = "#D8E7F5"
VANILLA = "#F8E4A8"
MINT = "#D9EBDD"
PEACH = "#F4CDBB"

BRAND = {
    "Cream White": CREAM,
    "Lavender": LAVENDER,
    "Pastel Pink": PINK,
    "Soft Blue": BLUE,
    "Vanilla Yellow": VANILLA,
    "Mint Green": MINT,
    "Peach": PEACH,
}

# --- Shared "ink" colours (faces, details) -----------------------------------
# Never pure black: LUMI uses a warm plum ink so faces stay soft.
INK = "#3A2B3F"          # pupils, lash lines, mouth lines
INK_SOFT = "#5B4560"     # brows, secondary lines
MOUTH_IN = "#8A3F55"     # open mouth interior
TONGUE = "#F08FA0"
TOOTH = "#FFF8F0"
BLUSH = "#F6A9BC"
PAD = "#F7B7C4"          # paw pads / toe beans
SPARKLE = "#FFFBEF"

# --- Per-creature colour scripts ----------------------------------------------
# root / mid / tip are the fur gradient (root is darker for depth, tip is the
# lightest and catches the rim light). face = short face-fur plate. iris = eye.
CREATURES = {
    "fluff": {
        "main": CREAM,
        "root": "#E9DCCF", "mid": "#FFF4E8", "tip": "#FFFDF9",
        "shadow_tint": "#DCD3EC",
        "face": "#FFF9F2", "skin": "#FBEBDD",
        "iris": "#6E9BD4", "iris_light": "#BFD9F2",
        "accent": BLUE, "brow": "#D8BFAE",
    },
    "luna": {
        "main": LAVENDER,
        "root": "#A994D6", "mid": "#D9C9F2", "tip": "#F3EDFC",
        "face": "#EFE8FA", "skin": "#E3D8F5",
        "iris": "#5B4A9E", "iris_light": "#B9A6EE",
        "accent": VANILLA, "brow": "#9C86C9",
        "tail_tip": "#8FA3E8", "moon": "#F8E4A8",
    },
    "puff": {
        "main": PEACH,
        "root": "#EDB09E", "mid": "#F4CDBB", "tip": "#FCEBE4",
        "swirl": "#F2B9D2", "swirl_tip": "#FBE3EE", "sky": "#CFE2F6",
        "face": "#FFF2EC", "skin": "#FADCCF",
        "iris": "#E0789A", "iris_light": "#F9C3D3",
        "accent": PINK, "brow": "#E4A08E",
    },
    "misty": {
        "main": BLUE,
        "root": "#A9C3E3", "mid": "#D8E7F5", "tip": "#F4F9FE",
        "face": "#EEF5FC", "skin": "#DCE9F6",
        "iris": "#4F8FB3", "iris_light": "#A9E0EC",
        "accent": "#BFE9F0", "brow": "#9DB6D3",
        "glow": "#CFEFFF",
    },
    "mushie": {
        "main": MINT,
        "root": "#A9CDB5", "mid": "#D9EBDD", "tip": "#F2F9F3",
        "belly": "#FFF4E8",
        "face": "#F6FBF4", "skin": "#E3F0E3",
        "iris": "#6B8F4E", "iris_light": "#CDE6A4",
        "accent": PEACH, "brow": "#9EC2A6",
        "cap": "#F2A99A", "cap_dark": "#DE8A7E", "cap_spot": "#FFF4E8",
        "gill": "#FBEBDC", "stem": "#FFF4E8",
    },
    "stella": {
        "main": VANILLA,
        "root": "#EFCB7C", "mid": "#F8E4A8", "tip": "#FFF7DC",
        "face": "#FFF8E2", "skin": "#FBEDC4",
        "iris": "#E08A3C", "iris_light": "#FFD58A",
        "accent": "#FFFBEF", "brow": "#E2B867",
        "glow": "#FFE9A6",
    },
}

# Extended colours of the ten friends (creatures_v2). Measured from the owner's reference
# pictures with the neighbours cut away: k-means in Lab, eight colours, largest area first.
# They include the light of the picture. "glow" is the colour of the parts that shine at night.
FRIENDS10 = {
    "lumia": {"coat": ["#623C1C", "#8C6446", "#E5AD78", "#FADAB6", "#AE6E3B", "#BA947A", "#331F0F", "#DA88A5"], "glow": "#FFE7C4", "glow_parts": "珍珠光球"},
    "puffy": {"coat": ["#AF907F", "#211816", "#8B6C58", "#3E2F29", "#C2ACA7", "#644E3A", "#EBCCB5", "#727589"], "glow": "#FFD98A", "glow_parts": "金星吊飾（微光）"},
    "fiona": {"coat": ["#99705E", "#9A5B38", "#C89F8B", "#F6DDC4", "#E29E69", "#502F23", "#B39CB3", "#6F6392"], "glow": "#8FC4FF", "glow_parts": "項鍊水晶、額花、耳墜、尾花"},
    "noah": {"coat": ["#727691", "#5F5A69", "#9E9099", "#76574D", "#3B3745", "#B28776", "#E0C6BF", "#4F5891"], "glow": "#9FC2FF", "glow_parts": "法杖星、帽上星、翅膀"},
    "milulu": {"coat": ["#C19676", "#F0CEB5", "#9E7E77", "#846785", "#C9A0A3", "#996449", "#705656", "#39211B"], "glow": "#8FC0FF", "glow_parts": "藍寶石、翅膀亮粉"},
    "yulian": {"coat": ["#EFD4CC", "#896D8A", "#A68186", "#D0A694", "#BFA3B8", "#AB7362", "#6D5253", "#47304F"], "glow": "#FFE08C", "glow_parts": "星星棒、月牙、花籃"},
    "nimo": {"coat": ["#B8B2AD", "#7D6F5E", "#8C908A", "#A79585", "#E5D3C2", "#4C453E", "#8E7085", "#AC8253"], "glow": "#FFD98A", "glow_parts": "蝴蝶結金星"},
    "vera": {"coat": ["#A78A79", "#C0AEAC", "#755E51", "#ECD8CC", "#857D8E", "#D8A269", "#9B6B3D", "#30241F"], "glow": "#FFC46E", "glow_parts": "燈瓶燭火、鈴鐺"},
    "doris": {"coat": ["#81505F", "#A57B69", "#7E533F", "#A35A39", "#D59365", "#F5CAAD", "#4E2A1B", "#A07590"], "glow": "#FFC46E", "glow_parts": "提燈、斗篷星屑"},
    "chichiro": {"coat": ["#AD8165", "#CDA993", "#875B44", "#9D8A87", "#6B5F54", "#F9DCBC", "#463123", "#A0C0DE"], "glow": "#9FD0FF", "glow_parts": "蝴蝶、背包花"},
}

# Mushie cap variants (collectable colourways)
MUSHIE_CAPS = {
    "peach": {"cap": "#F2A99A", "cap_dark": "#DE8A7E", "cap_spot": "#FFF4E8"},
    "lavender": {"cap": "#C7B1EC", "cap_dark": "#A992D8", "cap_spot": "#FFF4E8"},
    "vanilla": {"cap": "#F6D88A", "cap_dark": "#E6BE62", "cap_spot": "#FFFBEF"},
    "blue": {"cap": "#AFCBEB", "cap_dark": "#8FAEDA", "cap_spot": "#FFF4E8"},
}

# Studio backdrop gradients for presentation sheets (sRGB hex)
BACKDROPS = {
    "fluff": ("#F3EEF9", "#FFF4E8"),
    "luna": ("#E4DCF6", "#F6F1FC"),
    "puff": ("#FBE6EC", "#FFF2EA"),
    "misty": ("#E2EEF9", "#F5FAFE"),
    "mushie": ("#E3F1E6", "#FBF8EE"),
    "stella": ("#FBF0CF", "#FFF9EA"),
}
