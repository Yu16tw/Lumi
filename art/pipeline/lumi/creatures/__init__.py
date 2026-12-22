"""The ten friends, each modelled from the owner's own picture, each with ornaments
that are built in its own file only (friends10/).

The first six creatures are gone from this repository on purpose; only their ids
live on, because the app hands friendship earned with them over to the new friends.
"""
import importlib
import os

FRIENDS10 = ("lumia", "puffy", "fiona", "noah", "milulu", "yulian", "nimo", "vera", "doris", "chichiro")
_RENDERS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "renders"))


def group(name):
    if name not in FRIENDS10:
        raise ValueError(f"unknown friend {name}")
    return "friends10"


def load(name):
    return importlib.import_module(f"lumi.creatures.{group(name)}.{name}")


def renders(name):
    d = os.path.join(_RENDERS, "friends10", name)
    os.makedirs(d, exist_ok=True)
    return d
