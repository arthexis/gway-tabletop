"""Offline rulebook bindings. No live table, script execution or MCP registration."""
from dataclasses import dataclass
import json
from types import MappingProxyType

from . import masters, poker, tomo
from .decks import STANDARD, MASTERS_FIXTURE

BOOKS = MappingProxyType({book.MODE: book for book in (poker, tomo, masters)})


@dataclass(frozen=True)
class Binding:
    mode: str
    deck_spec: str
    deck_id: str

    def __post_init__(self):
        if not isinstance(self.deck_id, str) or not self.deck_id.strip():
            raise ValueError("Missing stable deck identity")
        if self.mode not in BOOKS or self.deck_spec not in BOOKS[self.mode].SPECS:
            raise ValueError("Incompatible rulebook and deck specification")

    def manifest(self):
        return json.dumps(dict(version=1, mode=self.mode, deck_spec=self.deck_spec,
                               deck_id=self.deck_id), sort_keys=True, separators=(",", ":"))

    @property
    def namespace(self):
        return self.mode, self.deck_id


def bind(existing, *, mode, deck_spec, deck_id):
    """Validate a proposed adoption. Migration requires separate explicit review."""
    candidate = Binding(mode, deck_spec, deck_id)
    if existing is not None and existing != candidate:
        raise ValueError("Conflicting prior binding")
    return candidate


def pinned_global(binding):
    """Return only an existing, verified updater payload for this rulebook."""
    import tabletop

    target = tabletop.TARGETS.get(binding.mode)
    if not target or target[1] != BOOKS[binding.mode].SOURCE:
        raise ValueError("No matching pinned Global")
    return tabletop.pinned(binding.mode)
