"""Poker owns the existing provider and local bridge operations."""
from .decks import STANDARD

MODE = "poker"
SPECS = (STANDARD,)
SOURCE = "lua/Global.lua"
