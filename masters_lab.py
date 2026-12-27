"""Create a new, standalone, local TTS save with two artwork-only cards."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw
from custom_game import validate, lua

ROOT = Path(__file__).resolve().parent
LAB = ROOT / "design" / "masters-halo"
SEASONS = ["Primavera", "Verano", "Otoño", "Invierno"]
COLORS = ["#a4d997", "#ffae62", "#e19bb1", "#93d9ee"]


def painting():
    art = Image.new("RGB", (448, 640))
    p = ImageDraw.Draw(art)
    for y in range(640):
        a, b, t = ((40, 51, 83), (255, 161, 120), y/360) if y < 360 else (
            (73, 125, 132), (17, 34, 53), (y-360)/280)
        p.line((0, y, 448, y), tuple(round(x+(z-x)*t) for x, z in zip(a, b)))
    p.ellipse((216, 138, 368, 290), "#ffe6af")
    p.polygon([0,210,138,298,222,324,312,306,448,224,448,360,0,360], "#8f5361")
    p.polygon([0,274,194,348,314,326,448,268,448,360,0,360], "#523c54")
    for i in range(46):
        x = 244+(i*23)%64
        p.line((x,366+i*4,x+18+i%8*6,364+i*4), "#f6c892", 2)
    p.polygon([0,460,76,448,180,506,262,596,448,522,448,640,0,640], "#172237")
    p.polygon([68,510,76,240,58,194,82,212,98,152,104,224,134,196,110,268,98,494], "#192537")
    p.polygon([0,100,62,72,98,84,128,70,206,126,106,142,74,188,0,158], "#213743")
    p.polygon([0,188,42,180,90,216,142,170,190,194,138,242,84,246,0,224], "#213743")
    return art


def frame(i):
    img = Image.new("RGB", (684, 542), "#202531")
    d = ImageDraw.Draw(img)
    c = COLORS[i]
    d.polygon([0,0,221,0,195,40,0,40], c)
    d.line((22,473,660,455), c, 2)
    if i == 0:
        d.arc((55,110,400,590), 180, 265, c, 3)
        for x,y in [(62,158),(113,337),(510,355)]:
            d.polygon([x,y,x+32,y-45,x+82,y-56,x+48,y-16], c)
        d.ellipse((52,166,170,284), "#141822", c, 4)
    else:
        if i == 1:
            for r in (90,110,130):
                d.arc((10,220-r,10+2*r,220+r), 28, 126, c, 4)
            d.polygon([18,140,200,112,152,155,182,171,18,198], c)
            d.polygon([510,388,660,285,648,346,503,419], c)
            shape = [54,167,168,167,163,236,145,267,111,291,77,267,59,236]
        elif i == 2:
            for x in (111,580):
                d.line([x-86,128,x+86,128], c, 3)
                d.line([x-70,292,x,128,x+70,292], c, 2)
                d.chord((x-70,246,x+70,338), 0, 180, c)
            shape = [111,155,182,225,111,295,40,225]
        else:
            d.line([18,382,72,311,99,329,148,255,218,349], c, 3)
            d.polygon([23,385,148,255,97,352,189,335,149,385], c)
            d.polygon([526,170,562,105,601,140,646,112,589,175], c)
            shape = [81,170,141,170,170,225,141,280,81,280,52,225]
        d.polygon(shape, "#141822", c, 4)
    d.polygon([487,203,674,188,657,270,481,284], "#111722")
    d.rectangle((222,110,462,446), outline=c, width=2)
    return img


def panel(color, card):
    key = card["id"]
    season = card["group"]-1
    parts = [f'<Panel id="{color}{key}" visibility="{color}" active="false" width="684" height="542" raycastTarget="false" allowDragging="false">']
    def element(tag, x, y, w, h, attrs):
        parts.append(f'<{tag} width="{w}" height="{h}" position="{x-342} {271-y} 0" raycastTarget="false" {attrs}/>')
    def label(x, y, w, size, text, ink="#fff4dc"):
        element("Text", x, y, w, size+14, f'fontSize="{size}" color="{ink}" text="{text}"')
    element("Image",342,271,684,542,f'image="frame{season}"')
    element("Image",342,278,224,320,'image="marine"')
    label(100,20,184,19,SEASONS[season].upper(),"#141822")
    label(342,49,238,15,"TALLER DE PRUEBA",COLORS[season])
    label(342,81,430,28,"Luz de la tarde")
    label(111,211,92,14,"PODER")
    label(111,242,72,33,card["power"])
    label(584,222,146,15,"HABILIDAD",COLORS[season])
    label(584,248,146,16,"Sin asignar")
    label(111,421,200,18,key)
    label(112,505,207,18,f'EFECTO / {card["effect"]}',COLORS[season])
    label(435,505,440,15,"Presupuesto de prueba · Sin condición asignada")
    return "".join(parts)+"</Panel>"


def build(folder, pair):
    game = json.loads((ROOT/"games/masters.json").read_text(encoding="utf8"))
    validate(game)
    cards = {c["id"]: c for c in game["cards"]}
    out = Path(folder).resolve()
    out.mkdir(parents=True, exist_ok=False)
    art = painting()
    art.save(out/"marine.png")
    back = Image.new("RGB", art.size, "#293044")
    back.save(out/"back.png")
    sheet = Image.new("RGB", (896,1280))
    for y in (0,640):
        for x in (0,448):
            sheet.paste(art,(x,y))
    sheet.save(out/"sheet.png")
    states, ids, panels = [], {}, []
    assets = [{"name":"marine","url":(out/"marine.png").as_uri(),"type":0}]
    for index, key in enumerate((("ARI2","CAN2"),("LIB2","CAP2"))[pair-1]):
        c = cards[key]
        n = c["group"]-1
        frame(n).save(out/f"frame{n}.png")
        assets.append(dict(name=f"frame{n}",url=(out/f"frame{n}.png").as_uri(),type=0))
        guid = f"ac00{n:02d}"
        ids[guid] = key
        panels.extend(panel(seat,c) for seat in ("White","Blue"))
        states.append(dict(Name="Card", GUID=guid, CardID=70100+index,
            GMNotes="gway:game:masters:"+key,
            Transform=dict(posX=index*7-3.5,posY=2,posZ=0,rotX=0,rotY=180,rotZ=0,
                           scaleX=1,scaleY=1,scaleZ=1),
            CustomDeck={"701":dict(FaceURL=(out/"sheet.png").as_uri(),
                BackURL=(out/"back.png").as_uri(), NumWidth=2,NumHeight=2,
                BackIsHidden=True,UniqueBack=False,Type=0)}))
    config = dict(xml="".join(panels),assets=assets,cards=ids)
    script = "local lab="+lua(config)+"\n"+(LAB/"focus.lua").read_text(encoding="utf8")
    save = dict(SaveName=f"Masters Halo Lab {pair}", GameMode="Custom", Table="Table_Round",
                ObjectStates=states,LuaScript=script,XmlUI="")
    (out/"Halo.json").write_text(json.dumps(save,ensure_ascii=False),encoding="utf8")
    return config


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("--pair",type=int,choices=[1,2],default=1)
    args = parser.parse_args()
    build(args.folder,args.pair)
