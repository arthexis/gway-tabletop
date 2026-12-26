# Offline rulebook registry

Related work in #19 and #20. This is the first migration step. Production
Lua adoption, save data, transport and CLI behavior are unchanged.

| Selected mode | Deck specification | Current entry |
| --- | --- | --- |
| poker | Standard poker | lua/Global.lua and existing poker provider |
| tomo | Compatible standard poker, independent of art | lua/Tomo.lua and Tomo-specific actions |
| masters | 108-slot synthetic custom fixture only | custom_game.py with lua/Custom.lua |

The caller validates physical identity before proposing a binding. Pass the
existing binding from the deck record on repeat adoption. Persist the returned
manifest under that stable deck ID when live adoption is integrated. Neither
artwork nor a compatible spec chooses the rulebook. The registry does not
establish the physical identity of a deck. Native acceptance still depends
on the existing validated mappings. Additional adapters require reviewed
manifests. Broader Tomo eligibility remains undefined.

Scope each future catalog, Notebook and narrative to its rulebook. Identify
components by stable identity, type and origin, with ownership separate from
custody. Physical GUIDs can change. For example a pawn keeps its originating
Máscara while Apuntar changes its target. Only classified gestures produce
actions. Keep transport, event correlation and persistence shared.

Prioritize #18 and #14. Future Masters authoring requires approved artwork,
IDs, names, effects and values for 108 custom cards. No authoring data is
imported. Keep the synthetic test deck separate. Its local generator embeds
asset paths and is outside the updater.

Run `python -m unittest discover -s tests -p test_rulebooks.py -v` from
the project root with the normal test dependencies. The pin tests use the
existing updater verifier and simulate Git output in shallow checkouts.
