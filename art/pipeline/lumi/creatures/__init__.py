"""Two casts, kept apart on purpose:

legacy6/    the first six creatures (archived: pictures in art/archive/creatures_v1)
friends10/  the ten new friends, each modelled from the user's own picture,
            each with ornaments that are built in its own file only
"""
import importlib
import os

LEGACY6 = ("puff", "stella", "luna", "mushie", "fluff", "misty")
FRIENDS10 = ("lumia", "puffy", "fiona", "noah", "milulu", "yulian", "nimo", "vera", "doris", "chichiro")
_RENDERS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "renders"))

_ARCHIVE = os.path.abspath(os.path.join(_RENDERS, "..", "archive", "creatures_v1", "renders"))


def group(name):
    return "legacy6" if name in LEGACY6 else "friends10"


def load(name):
    return importlib.import_module(f"lumi.creatures.{group(name)}.{name}")


def renders(name):
    d = os.path.join(_ARCHIVE if group(name) == "legacy6" else os.path.join(_RENDERS, "friends10"), name)
    os.makedirs(d, exist_ok=True)
    return d
