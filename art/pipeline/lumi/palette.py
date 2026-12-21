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
