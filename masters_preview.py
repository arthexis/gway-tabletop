"""Standalone, offline Masters gallery. No artwork downloads or existing save writes."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import Path
import zipfile

from PIL import Image, ImageDraw, ImageFont, ImageOps
from masters_lab import ROOT, LAB, COLORS, SEASONS, lua, validate

SIGNS = "Aries Taurus Gemini Cancer Leo Virgo Libra Scorpio Sagittarius Capricorn Aquarius Pisces".split()


def label(draw, box, value, size, ink="#fff7e7"):
    x, y, width, height = box
    for family in ("arial.ttf", "DejaVuSans.ttf"):
        try:
            font = ImageFont.truetype(family, size)
            break
        except OSError:
            continue
    else:
        font = ImageFont.load_default(size=size)
    lines = []
    for word in value.split():
        if lines and draw.textlength(lines[-1]+" "+word, font=font) <= width:
            lines[-1] += " "+word
        else:
            lines.append(word)
    if len(lines)*(size+5) > height and size > 16:
        return label(draw, box, value, size-1, ink)
    if len(lines)*(size+5) > height:
        lines = lines[:height//(size+5)]
        lines[-1] = lines[-1][:-2]+"…"
    draw.multiline_text((x, y), "\n".join(lines), fill=ink, font=font,
                        anchor="mm", align="center", spacing=4)


def halo(image, row, card):
    season = card["group"]-1
    accent = COLORS[season]
    panel = Image.new("RGBA", (1080, 800))
    d = ImageDraw.Draw(panel)
    for box in [(145,4,935,122), (4,319,192,481), (888,319,1076,481), (145,678,935,796)]:
        d.rounded_rectangle(box, [24, 40, 5, 12][season], "#121923fa", accent, 3)
    d.regular_polygon((185,63,20), [3, 12, 4, 6][season], rotation=45 if season == 2 else 0,
                      outline=accent, width=4)
    label(d, (549,29,665,40), row["artist"], 28, accent)
    label(d, (549,81,668,65), row["title"], 23)
    label(d, (98,359,170,50), "PODER", 23, accent)
    label(d, (98,427,165,82), str(card["power"]), 55)
    label(d, (982,359,168,50), SEASONS[season], 25, accent)
    label(d, (982,412,166,48), row["sign"], 23)
    label(d, (982,452,166,40), card["id"], 20)
    label(d, (540,715,735,54), f'{row["discipline"]}   /   Efecto {card["effect"]}', 28, accent)
    label(d, (540,760,730,45), "Valores de prueba · Habilidad pendiente", 22)
    art = ImageOps.contain(image, (664, 532), Image.Resampling.LANCZOS)
    x, y = (1080-art.width)//2, (800-art.height)//2
    d.rectangle((x-5,y-5,x+art.width+4,y+art.height+4), "#10121b", accent, 2)
    panel.paste(art, (x,y))
    return panel


def build(folder, archive, manifest):
    game = json.loads((ROOT/"games/masters.json").read_text(encoding="utf8"))
    validate(game)
    with open(manifest, encoding="utf-8-sig", newline="") as src:
        rows = sorted(csv.DictReader(src), key=lambda r: r["card_id"])
    if ([r["card_id"] for r in rows] != [f"{i:03}" for i in range(1,109)]
            or len({r["sha256"] for r in rows}) != 108
            or rows[57]["object_id"] != "459106" or "Ingres" not in rows[57]["artist"]):
        raise ValueError("Expected 108 distinct works including Ingres 058")
    out = Path(folder).resolve()
    out.mkdir(parents=True, exist_ok=False)
    w, h = 384, 536
    back = Image.new("RGB", (w,h), "#142235")
    pen = ImageDraw.Draw(back)
    for pad in (15,23):
        pen.rounded_rectangle((pad,pad,w-pad,h-pad), 14, outline="#dabc83", width=2)
    for angle in range(0,90,15):
        pen.regular_polygon((w//2,h//2,98),4,rotation=angle,outline="#dabc83",width=2)
    back.save(out/"back.png")
    assets, panels, ids, cards, decks = [], [], {}, [], {}
    transform = dict(posX=0,posY=3,posZ=0,rotX=0,rotY=180,rotZ=0,scaleX=1,scaleY=1,scaleZ=1)
    with zipfile.ZipFile(archive) as z:
        for i, (row, card) in enumerate(zip(rows, game["cards"], strict=True)):
            key = card["id"]
            info = z.getinfo(row["filename"])
            if row["sign"] != SIGNS[i//9] or info.file_size > 32_000_000:
                raise ValueError(f"Unexpected manifest slot {i+1}")
            data = z.read(info)
            if hashlib.sha256(data).hexdigest() != row["sha256"]:
                raise ValueError(f"Image checksum mismatch at {i+1}")
            with Image.open(io.BytesIO(data)) as src:
                image = ImageOps.exif_transpose(src).convert("RGB")
            path = out/f"{key}.png"
            halo(image, row, card).save(path)
            assets.append(dict(name=key,url=path.as_uri(),type=0))
            for color in ("White","Blue"):
                panels.append(f'<Panel id="{color}{key}" visibility="{color}" active="false" width="864" height="640" raycastTarget="false"><Image width="864" height="640" raycastTarget="false" image="{key}"/></Panel>')
            page, cell = divmod(i,54)
            number = 810+page
            sheet_path = out/f"faces{number}.jpg"
            if not cell:
                sheet = Image.new("RGB", (9*w,7*h), "#142235")
                for j in range(9):
                    sheet.paste(back, (j*w,6*h))
                decks[str(number)] = dict(FaceURL=sheet_path.as_uri(),BackURL=(out/"back.png").as_uri(),
                                          NumWidth=9,NumHeight=7,BackIsHidden=True,UniqueBack=False,Type=0)
            sheet.paste(ImageOps.fit(image,(w,h),Image.Resampling.LANCZOS), (cell%9*w,cell//9*h))
            if cell == 53:
                sheet.save(sheet_path,quality=95,subsampling=0)
            guid = f"af{i:04x}"
            ids[guid] = key
            cards.append(dict(Name="Card", GUID=guid, CardID=number*100+cell,Transform=transform,
                              GMNotes="gway:game:masters:"+key,CustomDeck={str(number):decks[str(number)]}))
    # Start with one work per season, including the fixed Ingres.
    order = [0,27,57,81]
    cards = [cards[i] for i in order+[i for i in range(108) if i not in order]]
    deck = dict(Name="Deck", GUID="feed08", Transform=dict(transform,rotZ=180),
                Nickname="Masters of the Art · Preview", CustomDeck=decks,
                DeckIDs=[c["CardID"] for c in cards], ContainedObjects=cards)
    config = dict(xml="".join(panels),assets=assets,cards=ids,preview=True)
    script = "local lab="+lua(config)+"\n"+(LAB/"focus.lua").read_text(encoding="utf8")
    save = dict(SaveName="Masters of the Art Preview", GameMode="Custom", Table="Table_Round",
                ObjectStates=[deck], LuaScript=script, XmlUI="")
    (out/"Masters.json").write_text(json.dumps(save,ensure_ascii=False),encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder")
    parser.add_argument("archive")
    parser.add_argument("manifest")
    args = parser.parse_args()
    build(args.folder,args.archive,args.manifest)
