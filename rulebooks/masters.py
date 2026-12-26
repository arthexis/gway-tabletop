"""Only the existing synthetic prototype is available for offline tests."""
from .decks import MASTERS_FIXTURE

MODE = "masters"
SPECS = (MASTERS_FIXTURE,)
SOURCE = "lua/Custom.lua"
FIXTURE = "games/masters.json"
