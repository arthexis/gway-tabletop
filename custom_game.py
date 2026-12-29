"""Validate a card game fixture and build a TTS deck and standalone Global script."""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 300, 420
SHEET = 54  # Six rows of nine faces, plus one hidden row.
PALETTE = ["#116254", "#af4126", "#975807", "#354582"]


def check(condition):
    if not condition:
        raise ValueError("invalid custom game definition")


def validate(game):
    check(type(game) is dict and set(game) == {"id", "title", "rules", "cards", "wounds", "opening"})
    check(game["rules"] in ("masters", "sandbox"))
    check(re.fullmatch("[a-z][a-z0-9_]{0,23}", game["id"]))
    check(type(game["title"]) is str and 1 <= len(game["title"]) <= 26)
    check(type(game["cards"]) is list and 2 <= len(game["cards"]) <= 216)
    check(type(game["opening"]) is int and 0 <= game["opening"] <= min(10, len(game["cards"])//2))
    check(type(game["wounds"]) is int and 2 <= game["wounds"] <= 20)
    ids = set()
    for c in game["cards"]:
        check(set(c) == {"id", "name", "group", "power", "effect"})
        check(re.fullmatch("[A-Z][A-Z0-9_]{0,11}", c["id"]) and c["id"] not in ids)
        ids.add(c["id"])
        check(type(c["name"]) is str and 1 <= len(c["name"]) <= 20)
        check(type(c["group"]) is int and 1 <= c["group"] <= 4)
        check(all(type(c[k]) is int and 0 <= c[k] <= 3 for k in ("power", "effect")))
        if game["rules"] == "masters":
            check(c["power"] + c["effect"] == 3)


def lua(value):
    if isinstance(value, dict):
        return "{" + ",".join("["+lua(k)+"]="+lua(v) for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "{" + ",".join(map(lua, value)) + "}"
    if type(value) is str:
        check(value.isprintable())
    return json.dumps(value, ensure_ascii=False)


def face(game, card=None):
    ink = PALETTE[card["group"]-1] if card else "#18213b"
    paper = "#fcf1d7"
    image = Image.new("RGB", (W,H), ink)
    p = ImageDraw.Draw(image)
    p.rounded_rectangle((12,12,287,407), 12, outline="#e2bd71", width=2)

    def label(y, s, size):
        while size > 8:
            font = ImageFont.load_default(size=size)
            if p.textlength(s, font=font) < W-42:
                break
            size -= 1
        p.text((150,y), s, anchor="mm", font=font, fill=paper)

    if card:
        label(48, card["id"], 22)
        label(96, card["name"], 32)
        label(316, f"Power  {card['power']}    /    Effect  {card['effect']}", 22)
        label(372, game["title"], 18)
    else:
        label(72, game["title"], 24)
    for angle in range(0, 90, 15):
        p.regular_polygon((150,200,78), 4, rotation=angle, outline="#e2bd71")
    p.ellipse((104,154,196,246), fill=ink, outline=paper, width=2)
    label(200, str(card["power"]) if card else "*", 52)
    return image


def native_deck(title, transform, decks, cards):
    """Shared native TTS object for rulebooks and offline art-only editions."""
    return dict(Name="Deck", Transform=transform, Nickname=title, CustomDeck=decks,
                DeckIDs=[c["CardID"] for c in cards], ContainedObjects=cards)


def build(game, folder):
    validate(game)
    folder = Path(folder).resolve()
    folder.mkdir(parents=True, exist_ok=True)
    back = face(game)
    back.save(folder/"back.png")
    decks, cards = {}, []
    transform = dict(posX=0, posY=2, posZ=0, rotX=0, rotY=180, rotZ=180,
                     scaleX=1, scaleY=1, scaleZ=1)
    for i, card in enumerate(game["cards"]):
        page, cell = divmod(i, SHEET)
        key = 701+page
        path = folder/f"faces-{page}.png"
        if not cell:
            sheet = Image.new("RGB", (9*W,7*H))
            for j in range(63):
                sheet.paste(back, (j%9*W,j//9*H))
            decks[str(key)] = dict(FaceURL=path.as_uri(), BackURL=(folder/"back.png").as_uri(),
                                   NumWidth=9, NumHeight=7, BackIsHidden=True, UniqueBack=False, Type=0)
        sheet.paste(face(game,card), (cell%9*W,cell//9*H))
        if cell == SHEET-1 or i == len(game["cards"])-1:
            sheet.save(path)
        cards.append(dict(Name="Card", Transform=transform, CardID=key*100+cell,
                          GMNotes=f"gway:game:{game['id']}:{card['id']}",
                          CustomDeck={str(key):decks[str(key)]}))
    deck = native_deck(game["title"], transform, decks, cards)
    (folder/"Deck.json").write_text(json.dumps(dict(ObjectStates=[deck])), encoding="utf-8")
    stamp = hashlib.sha256(json.dumps(game, sort_keys=True).encode()).hexdigest()
    code = Path(__file__).with_name("lua").joinpath("Custom.lua").read_text(encoding="utf-8")
    (folder/"Global.lua").write_text("local stamp="+lua(stamp)+"\nlocal definition="+lua(game)+"\nlocal templates="+lua(cards)
                                     +"\n"+code, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("definition", type=Path)
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    build(json.loads(args.definition.read_text(encoding="utf-8")), args.folder)
