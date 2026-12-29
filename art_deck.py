"""Build a local, script-free TTS art deck from an authorized CSV and ZIP."""
import argparse
import csv
import io
import json
from pathlib import Path
import re
import zipfile

from PIL import Image, ImageDraw, ImageFont, ImageOps

from custom_game import SHEET, native_deck
from save_upgrade import parse, read_file
from tabletop import digest

SIZE = (448, 576)
FIELDS = {"card_id", "short_name", "power", "power_status", "art_status",
          "filename", "sha256", "source"}
INK, GOLD, PAPER = "#142235", "#edca83", "#fff9e9"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def manifest(path, count, preview):
    check(2 <= count <= 216, "Invalid count")
    raw = read_file(path, 2_000_000).decode("utf-8-sig")
    reader = csv.DictReader(io.StringIO(raw, newline=""))
    fields = reader.fieldnames or []
    check(FIELDS <= set(fields) and len(fields) == len(set(fields)), "Invalid columns")
    rows = list(reader)
    check(len(rows) == count and all(None not in r and None not in r.values() for r in rows),
          "Incomplete manifest")
    rows.sort(key=lambda r: r["card_id"])
    for n, r in enumerate(rows, 1):
        error = f"Check manifest slot {n:03}"
        check(r["card_id"] == f"{n:03}", error)
        name = r["short_name"]
        check(name == name.strip() and len(name) <= 48 and (not name or name.isprintable()), error)
        power = r["power"]
        status = r["power_status"]
        check((status == "absent" and power == "") or
              (status in ("approved", "provisional") and re.fullmatch(r"-?[0-9]{1,4}", power)), error)
        if r["art_status"] == "authorized":
            check(name and r["source"].strip() and r["filename"]
                  and re.fullmatch("[0-9a-f]{64}", r["sha256"]), error)
        else:
            check(preview and r["art_status"] == "placeholder", error)
        check(preview or status == "approved", error)
    return rows


def artwork(z, row):
    if row["art_status"] == "placeholder":
        return None
    name = row["filename"]
    error = "Check authorized image at slot " + row["card_id"]
    check(sum(i.filename == name for i in z.infolist()) == 1, error)
    info = z.getinfo(name)
    check(0 < info.file_size <= 32_000_000 and not info.flag_bits & 1, error)
    data = z.read(info)
    check(digest(data) == row["sha256"], error)
    with Image.open(io.BytesIO(data), formats=["JPEG", "PNG", "WEBP"]) as src:
        check(src.width * src.height <= 40_000_000 and not getattr(src, "is_animated", False), error)
        return ImageOps.exif_transpose(src).convert("RGBA")


def label(draw, center, text, width, size, color):
    for points in range(size, 17, -2):
        for family in ("arial.ttf", "DejaVuSans.ttf"):
            try:
                font = ImageFont.truetype(family, points)
                break
            except OSError:
                continue
        else:
            font = ImageFont.load_default(size=points)
        if draw.textlength(text, font=font) <= width:
            draw.text(center, text, fill=color, font=font, anchor="mm")
            return
    raise ValueError("Provide a shorter approved display name")


def face(row, image):
    # Two-times inspection proof. Keep the complete image above the caption.
    card = Image.new("RGB", (896, 1152), INK)
    d = ImageDraw.Draw(card)
    if image is None:
        label(d, (448, 484), "VISTA PENDIENTE " + row["card_id"], 800, 48, GOLD)
    else:
        art = ImageOps.contain(image, (872, 984), Image.Resampling.LANCZOS)
        card.paste(art, ((896-art.width)//2, (1008-art.height)//2), art)
    d.line((12, 1009, 884, 1009), fill=GOLD, width=3)
    d.line((650, 1028, 650, 1130), fill=GOLD, width=2)
    label(d, (326, 1076), row["short_name"] or row["card_id"], 612, 60, PAPER)
    caption = "PODER" if row["power_status"] != "provisional" else "PODER PROV."
    label(d, (770, 1044), caption, 216, 28, GOLD)
    label(d, (770, 1100), row["power"] or "—", 216, 64, PAPER)
    return card


def common_back():
    back = Image.new("RGB", SIZE, INK)
    pen = ImageDraw.Draw(back)
    for pad in (12, 20):
        pen.rounded_rectangle((pad, pad, 447-pad, 575-pad), 14, outline=GOLD, width=2)
    for angle in range(0, 90, 15):
        pen.regular_polygon((224, 288, 116), 4, rotation=angle, outline=GOLD, width=2)
    return back


def write_json(path, value):
    with path.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, ensure_ascii=False, indent=2)


def mappings(previous, deck, out):
    """Only accept our original script-free export as the atlas binding."""
    old = parse(read_file(previous / "Scene.json").decode("utf-8"))
    error = "Use the matching original script-free export"
    check(old.get("LuaScript") == "" and old.get("XmlUI") == ""
          and len(old["ObjectStates"]) == 1, error)
    prior = old["ObjectStates"][0]
    check(prior["GUID"] == deck["GUID"] and prior["DeckIDs"] == deck["DeckIDs"]
          and [(c["GUID"], c["CardID"]) for c in prior["ContainedObjects"]] ==
              [(c["GUID"], c["CardID"]) for c in deck["ContainedObjects"]], error)
    links = {}
    for key, spec in deck["CustomDeck"].items():
        before = prior["CustomDeck"][key]
        for field, name in (("FaceURL", f"faces{key}.png"), ("BackURL", "back.png")):
            check(before[field] == (previous/name).as_uri(), error)
            links[name] = dict(old=before[field], file=name, sha256=digest(read_file(out/name)))
        check(before | {"FaceURL": spec["FaceURL"], "BackURL": spec["BackURL"]} == spec, error)
    return list(links.values())


def build(folder, archive, csv_path, *, count=108, preview=False, previous=None):
    rows = manifest(csv_path, count, preview)
    out = Path(folder).resolve()
    out.mkdir(parents=True, exist_ok=False)
    proofs = out / "proofs"
    proofs.mkdir()
    back = common_back()
    back.save(out / "back.png")
    cards, specs, index = [], {}, {}
    transform = dict(posX=0, posY=3, posZ=0, rotX=0, rotY=180, rotZ=0,
                     scaleX=1, scaleY=1, scaleZ=1)
    w, h = SIZE
    with zipfile.ZipFile(archive) as z:
        for i, row in enumerate(rows):
            page, cell = divmod(i, SHEET)
            number = 810 + page
            key = str(number)
            atlas = out / f"faces{key}.png"
            if not cell:
                sheet = Image.new("RGB", (9*w, 7*h), INK)
                for j in range(63):
                    sheet.paste(back, (j%9*w, j//9*h))
                specs[key] = dict(FaceURL=atlas.as_uri(), BackURL=(out/"back.png").as_uri(),
                                  NumWidth=9, NumHeight=7, BackIsHidden=True, UniqueBack=False, Type=0)
            proof = face(row, artwork(z, row))
            slot = row["card_id"]
            proof.save(proofs / (slot + ".png"))
            sheet.paste(proof.resize(SIZE, Image.Resampling.LANCZOS), (cell%9*w, cell//9*h))
            if cell == SHEET-1 or i == len(rows)-1:
                sheet.save(atlas)
            card_id = number*100 + cell
            guid = f"af{i:04x}"
            cards.append(dict(Name="Card", GUID=guid, CardID=card_id,
                              Transform=transform, CustomDeck={key: specs[key]}))
            index[slot] = dict(CardID=card_id, GUID=guid, short_name=row["short_name"],
                               power=row["power"], power_status=row["power_status"],
                               ability=row.get("ability", ""), art_status=row["art_status"],
                               source=row["source"] if row["art_status"] == "authorized" else "",
                               sha256=row["sha256"] if row["art_status"] == "authorized" else "")
    title = "Art deck preview" if preview else "Art deck"
    deck = native_deck(title, dict(transform, rotZ=180), specs, cards)
    deck["GUID"] = "feed08"
    if previous is not None:
        write_json(out / "update.json", mappings(Path(previous).resolve(), deck, out))
    write_json(out / "inspection.json", index)
    write_json(out / "Deck.json", dict(ObjectStates=[deck]))
    write_json(out / "Scene.json", dict(SaveName=title, GameMode="Custom", Table="Table_Round",
                                       LuaScript="", XmlUI="", ObjectStates=[deck]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("archive", type=Path)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--count", type=int, default=108)
    parser.add_argument("--preview", action="store_true")
    parser.add_argument("--previous", type=Path)
    args = parser.parse_args()
    try:
        build(args.folder, args.archive, args.manifest, count=args.count,
              preview=args.preview, previous=args.previous)
    except Exception as exc:
        if type(exc) is ValueError and str(exc).startswith(("Check manifest slot ", "Check authorized image at slot ")):
            parser.exit(1, str(exc) + "\n")
        parser.exit(1, "Build stopped. Check local inputs and use a fresh private folder. Discard incomplete output.\n")
