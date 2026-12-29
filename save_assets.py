"""Only replace explicitly reviewed image URLs in TTS object records."""
import re

from tabletop import require, digest


def replacements(table, manifest, patches, read_file, parse):
    spec = parse(read_file(manifest, 65536).decode("utf-8-sig"))
    require(type(spec) is list and 1 <= len(spec) <= 64, "Expected 1–64 image mappings.")
    rules, resources = {}, {}
    for entry in spec:
        require(type(entry) is dict and set(entry) == {"old", "file", "sha256"}
                and all(type(v) is str for v in entry.values())
                and re.fullmatch(r"[A-Za-z0-9_-]{1,100}\.png", entry["file"])
                and entry["old"].strip() and entry["old"] not in rules,
                "Invalid or duplicate local image mapping.")
        path = manifest.parent.resolve() / entry["file"]
        raw = read_file(path)
        require(digest(raw) == entry["sha256"] and raw.startswith(b"\x89PNG\r\n\x1a\n")
                and entry["old"] != path.as_uri(), "Invalid local image or digest.")
        try:
            from PIL import Image
        except ImportError:
            require(False, "Install Pillow for image upgrades.")
        try:
            from io import BytesIO
            with Image.open(BytesIO(raw), formats=["PNG"]) as im:
                require(im.width * im.height <= 40_000_000, "Image too large.")
                im.verify()
            with Image.open(BytesIO(raw), formats=["PNG"]) as im:
                im.load()
        except (ValueError, OSError, SyntaxError, Image.DecompressionBombError):
            require(False, "Cannot validate PNG. Check Pillow and local image.")
        resources[path] = entry["sha256"]
        rules[entry["old"]] = path.as_uri()

    matched = set()

    def field(record, key, path):
        require(type(record) is dict and type(record.get(key, "")) is str, "Bad image field.")
        value = record.get(key)
        if value in rules:
            patches[path + (key,)] = rules[value]
            matched.add(value)

    def visit(obj, path):
        if "CustomImage" in obj:
            field(obj["CustomImage"], "ImageURL", path + ("CustomImage",))
        decks = obj.get("CustomDeck", {})
        require(type(decks) is dict, "Bad custom deck.")
        for number, deck in decks.items():
            for key in ("FaceURL", "BackURL"):
                field(deck, key, path + ("CustomDeck", number))
        for key in ("ContainedObjects", "ChildObjects", "States"):
            children = obj.get(key, [])
            for k, child in (children.items() if type(children) is dict else enumerate(children)):
                visit(child, path + (key, k))

    for i, obj in enumerate(table["ObjectStates"]):
        visit(obj, ("ObjectStates", i))
    require(matched == rules.keys(), "One or more image references were not found.")
    return resources
