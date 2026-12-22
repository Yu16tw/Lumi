"""Two casts, kept apart on purpose:

legacy6/    the first six creatures (still the ones inside the app, on hold)
friends10/  the ten new friends, each modelled from the user's own picture,
            each with ornaments that are built in its own file only
"""
import importlib
import os

LEGACY6 = ("puff", "stella", "luna", "mushie", "fluff", "misty")
FRIENDS10 = ("chumilon", "yamboya", "ligudo", "nomotuan", "shinyinli", "umiaran", "aoyurin", "yuemisa", "fuyamien", "guzuron")
_RENDERS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "renders"))


def group(name):
    return "legacy6" if name in LEGACY6 else "friends10"


def load(name):
    return importlib.import_module(f"lumi.creatures.{group(name)}.{name}")


def renders(name):
    d = os.path.join(_RENDERS, group(name), name)
    os.makedirs(d, exist_ok=True)
    return d
