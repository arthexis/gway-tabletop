**Before starting** use Games → Saved Games → Load on the target lab copy. Saving a second copy or overwriting it does not change the loaded slot used by Save & Play. A matching Lua, XML and manual save are insufficient to identify the loaded slot. Stop on any mismatch and inspect both files before further action.

# Tomo · physical regression checklist

Use a disposable copy with a fresh backup. Keep the original closed. After updating, verify the pinned Lua and saved Global XML. A single save notification during reload requires matching updated disk scripts/XML as well as the normal script callback and independent readback. Unexpected IDs, duplicate notifications and Lua errors stop verification. Never retry a write automatically.

* As host without a personal deck, right-click the locked top of a legacy pile and choose **Armar el Mazo**. Keep the stack locked. Check counts, order within both orientations, ownership and marks after reload. A temporary reveal must be resolved first.
* Use **Limpiar la Mesa** with three or more public Ofrendas and again with an existing shared Pozo. Check the first Card-to-Deck transition, subsequent inserts, exact order and the untouched hands and Amarres. Repeat with several owners.
* Cleanup attempts to return the original physical cards to their previous locations on failure. If the engine cannot prove identities or the prior order, stop and reload the last clean copy without saving. A save during routing is flagged incomplete. TTS lacks an atomic multi-object transaction. Never continue from an interrupted conversion or return.
* Verify the top draw to visible Ofrenda, top draw to valid concealed Misterio and hand to valid Misterio. Expect Tentar el Velo once, Jalar la Palanca once and no Jalar respectively. No hidden face in chat.

Physical validation remains pending for this revision. Record the stage and counts only, never saves, private hands, notes or script contents.
