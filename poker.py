"""Build a local Tabletop Simulator saved object with an original poker sheet."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RANKS = "A 2 3 4 5 6 7 8 9 10 J Q K".split()
CARDS = [rank + suit for suit in "SHDC" for rank in RANKS] + ["JOKER_RED", "JOKER_BLACK"]
W, H = 300, 420
INK, RED, PAPER = "#142943", "#bf233c", "#fffaf0"
KEY = 541


def face(card):
    img = Image.new("RGB", (W, H), PAPER)
    pen = ImageDraw.Draw(img)
    pen.rounded_rectangle((11, 11, W-12, H-12), 15, outline="#b49a68", width=2)
    if card is None:
        pen.rounded_rectangle((18, 18, W-19, H-19), 12, fill=INK)
        for x in range(38, W-30, 32):
            for y in range(34, H-30, 32):
                pen.polygon([(x,y-10),(x+8,y),(x,y+10),(x-8,y)], outline="#dcb774", width=2)
        return img
    joker = card.startswith("JOKER")
    color = RED if card == "JOKER_RED" or card[-1] in "HD" else INK
    rank = "JOKER" if joker else card[:-1]

    def label(x, y, text, size):
        pen.text((x,y), text, font=ImageFont.load_default(size=size), fill=color, anchor="mm")

    def pip(x, y, radius):
        def point(dx, dy):
            return (x+radius*dx, y+radius*dy)

        def dot(dx, dy, r):
            pen.ellipse([point(dx-r,dy-r), point(dx+r,dy+r)], fill=color)

        def shape(*points):
            pen.polygon([point(*p) for p in points], fill=color)

        if card[-1] == "D":
            shape((0,-1),(.74,0),(0,1),(-.74,0))
        elif card[-1] == "C":
            for p in [(0,-.51),(-.46,.16),(.46,.16)]:
                dot(*p,.48)
        else:
            sign = 1 if card[-1] == "H" else -1
            for dx in (-.40,.40):
                dot(dx,-.31*sign,.52)
            shape((-.84,-.04*sign),(.84,-.04*sign),(0,.97*sign))
        if card[-1] in "SC":
            shape((0,-.12),(-.32,.93),(.32,.93))

    label(48, 48, "J" if joker else rank, 44)
    if not joker:
        pip(48, 94, 18)
    img.paste(img.crop((0,0,84,120)).rotate(180), (W-84,H-120))
    label(150, 210 if joker else 152, rank, 70 if joker else 110)
    if joker:
        label(150, 270, card.split("_")[1], 26)
    else:
        pip(150, 274, 55)
    return img


def build(folder, include_jokers=True):
    folder = Path(folder).resolve()
    folder.mkdir(parents=True, exist_ok=True)
    back = face(None)
    sheet = Image.new("RGB", (9*W, 7*H))
    for i in range(63):
        sheet.paste(face(CARDS[i]) if i < 54 else back, (i%9*W, i//9*H))
    front_path, back_path = folder/"faces.png", folder/"back.png"
    sheet.save(front_path)
    back.save(back_path)
    custom = {str(KEY): dict(FaceURL=front_path.as_uri(), BackURL=back_path.as_uri(),
                             NumWidth=9, NumHeight=7, BackIsHidden=True,
                             UniqueBack=False, Type=0)}
    transform = dict(posX=0, posY=2, posZ=0, rotX=0, rotY=180, rotZ=180,
                     scaleX=1, scaleY=1, scaleZ=1)
    cards = [dict(Name="Card", CardID=KEY*100+i, GMNotes="gway:poker:"+card,
                  Transform=transform, CustomDeck=custom) for i, card in enumerate(CARDS)]
    n = 54 if include_jokers else 52
    deck = dict(Name="Deck", Nickname="GWay Poker", Transform=transform,
                DeckIDs=[c["CardID"] for c in cards[:n]], CustomDeck=custom,
                ContainedObjects=cards[:n])
    for i, card in enumerate(cards[n:]):
        card.update(Locked=True, Transform=dict(transform, posX=5+i*4))
    output = folder/"GWayPoker.json"
    output.write_text(json.dumps(dict(ObjectStates=[deck]+cards[n:]), indent=2),
                      encoding="utf-8")
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--include-jokers", action=argparse.BooleanOptionalAction, default=True)
    args = parser.parse_args()
    print(build(args.folder, args.include_jokers))
