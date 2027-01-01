"""Generate an isolated Tabletop Simulator scene for visual event rehearsals."""
import argparse
import json
import math
from pathlib import Path
from xml.etree import ElementTree as ET

from PIL import Image, ImageDraw, ImageFont

from custom_game import lua

NAMES = ("Niebla", "Vigilia", "Cauce", "Umbral", "Bruma", "Eco",
         "Órbita", "Rastro", "Fulgor", "Pausa", "Ocaso", "Aurora")
COLORS = ("#203547", "#432a48", "#14524d", "#684234")
ROOT = Path(__file__).resolve().parent


def pose(x, z, *, flipped=False):
    return dict(posX=x, posY=1.15, posZ=z, rotX=0, rotY=180,
                rotZ=180 if flipped else 0, scaleX=1, scaleY=1, scaleZ=1)


def card_art(index):
    image = Image.new("RGB", (480, 640), COLORS[index % len(COLORS)])
    draw = ImageDraw.Draw(image)
    for j in range(14):
        radius = 115 + j*9
        cx, cy = 240+int(54*math.sin(index+j/5)), 297+int(60*math.cos(index+j/4))
        draw.arc((cx-radius,cy-radius,cx+radius,cy+radius), j*16, j*16+207,
                 ("#dcaa6b", "#77a39b", "#c5a1ac")[j%3], width=5)
    return image


MARGIN=(52,48)
CARD_SIZE=(480,640)


def font(size):
    try:
        return ImageFont.truetype("DejaVuSerif.ttf",size)
    except OSError:
        return ImageFont.load_default(size=size)


def badge_layout(index, mode, *, resistance=None):
    """Coordinates relative to the artwork. Preserve the lateral offsets in hand."""
    y = {"table":560, "hand":116}[mode]
    groups = (((0,0),), ((0,-30),(0,30)), ((0,-31),(-31,31),(31,31)))
    centers = [(466+dx,y+dy) for dx,dy in groups[index%3 if resistance is None else resistance-1]]
    return (-13,y-48,78,y+48), centers


def draw_symbol(draw, x, y, symbol):
    ink="#c9eee8"
    if symbol=="blade":
        draw.polygon([(x,y-16),(x+5,y-5),(x+2,y+8),(x-2,y+8),(x-5,y-5)],fill=ink)
        draw.line((x-9,y+7,x+9,y+7),fill=ink,width=3)
        draw.line((x,y+7,x,y+15),fill=ink,width=3)
    elif symbol=="veil":
        draw.arc((x-12,y-13,x+12,y+10),180,360,fill=ink,width=3)
        draw.line([(x-12,y-2),(x-9,y+13),(x+9,y+13),(x+12,y-2)],fill=ink,width=3)
    elif symbol=="cup":
        draw.arc((x-11,y-13,x+11,y+7),0,180,fill=ink,width=4)
        draw.line((x,y+6,x,y+14),fill=ink,width=3)
        draw.line((x-7,y+14,x+7,y+14),fill=ink,width=3)
    elif symbol=="thread":
        draw.arc((x-12,y-11,x+7,y+7),45,346,fill=ink,width=3)
        draw.arc((x-6,y-5,x+12,y+13),220,155,fill=ink,width=3)
    elif symbol=="shield":
        draw.polygon(((x,y-15),(x+11,y-7),(x+8,y+7),(x,y+14),(x-8,y+7),(x-11,y-7)),fill=ink)
    else:
        raise ValueError("Unknown visual symbol")


def card_overlay(index, mode, name=None, *, power=None, symbols=None, title_font=font):
    margin_x,margin_y=MARGIN
    overlay=Image.new("RGBA",(CARD_SIZE[0]+2*margin_x,CARD_SIZE[1]+2*margin_y))
    draw=ImageDraw.Draw(overlay)
    name = NAMES[index] if name is None else name
    size=72
    while size>18 and draw.textlength(name,font=title_font(size))>456:
        size-=2
    name_font=title_font(size)
    # Center the visible ink on the card edge, including the descenders.
    bbox=draw.textbbox((0,0),name,font=name_font,anchor="mm")
    title_y=margin_y+6-(bbox[1]+bbox[3])//2
    draw.text((margin_x+242,title_y+4),name,font=name_font,fill="#080e16",
              anchor="mm",stroke_width=5)
    draw.text((margin_x+240,title_y),name,font=name_font,fill="#fff3d7",
              anchor="mm",stroke_width=1,stroke_fill="#35283a")
    (x0,y0,x1,y1),centers=badge_layout(index,mode,resistance=None if symbols is None else len(symbols))
    draw.rounded_rectangle((margin_x+x0,margin_y+y0,margin_x+x1,margin_y+y1),
                           12,fill="#162438",outline="#ffd581",width=3)
    draw.text((margin_x+(x0+x1)//2,margin_y+(y0+y1)//2),str(index%4+1 if power is None else power),
              font=font(68),fill="#fff3d7",anchor="mm")
    for i,(x,y) in enumerate(centers):
        x+=margin_x
        y+=margin_y
        draw.ellipse((x-28,y-28,x+28,y+28),fill="#142536",outline="#c9eee8",width=4)
        symbol = "shield" if symbols is None else symbols[i]
        draw_symbol(draw,x,y,symbol)
    return overlay


def card_composite(index, mode, name=None, *, art=None, **overlay_options):
    overlay=card_overlay(index,mode,name,**overlay_options)
    composition=Image.new("RGBA",overlay.size)
    composition.paste(card_art(index) if art is None else art,MARGIN)
    composition.alpha_composite(overlay)
    return composition


def image_card(index):
    # TTS card sheets stay inside the card quad. Keep the table geometry as the reference.
    matte=Image.new("RGB",(CARD_SIZE[0]+2*MARGIN[0],CARD_SIZE[1]+2*MARGIN[1]),"#101b29")
    card=card_composite(index,"table")
    matte.paste(card,(0,0),card)
    return matte.resize(CARD_SIZE,Image.Resampling.LANCZOS)


def ui():
    root=ET.Element("Panel",dict(width="720",height="144",alignment="UpperCenter",
                                 color="#182536EE"))
    layout=ET.SubElement(root,"VerticalLayout",dict(padding="10 10 7 7",spacing="3"))
    ET.SubElement(layout,"Text",dict(id="story",text="Laboratorio visual · espera a ambos asientos",
                                     color="#FFF4DD",fontSize="20"))
    for color in ("White","Blue"):
        line=ET.SubElement(layout,"HorizontalLayout",visibility=color)
        ET.SubElement(line,"Text",dict(text="Poder restante",color="#FFFFFF"))
        ET.SubElement(line,"Text",dict(id="reserve"+color,text="0",color="#FFD581"))
        for n in range(1,5):
            ET.SubElement(line,"Button",dict(id=f"pick{color}{n}",text="Opcional",
                onClick="visualStage",active="true" if n==1 else "false"))
        ET.SubElement(line,"Button",dict(id="ready"+color,text="Listo",onClick="visualReady"))
    controls=ET.SubElement(layout,"HorizontalLayout",visibility="White")
    for key,label in (("calm","Normal"),("quick","Rápido")):
        ET.SubElement(controls,"Button",dict(id=key,text=label,onClick="visualTempo"))
    ET.SubElement(controls,"Button",dict(text="Detener",onClick="visualStop"))
    return ET.tostring(root,encoding="unicode")


def events():
    result=[]
    for i in range(9):
        a,b=i%5,(i+1)%5
        result.append(dict(kind="challenge",source=f"df{a:04x}",target=f"df{b:04x}",
                           caption=f"Reto {i+1} · {NAMES[a]} → {NAMES[b]}",reward="Ventaja de prueba"))
    result += [
        dict(kind="destroy",source="df0005",target="df0006",destination=[-10,1.2,3],
             caption="Eco → Órbita",reward="Órbita sale al Archivo"),
        dict(kind="destroy",source="df0006",target="df0005",destination=[-10,1.3,-3],
             caption="Órbita → Eco · respuesta ya programada",reward="Eco sale al Archivo"),
        dict(kind="power",source="df0001",target="df0002",defender="Blue",capacity=3,
             draws=[dict(token=f"df00a{i}",color="White" if i%2 else "Blue") for i in range(1,5)],
             remaining=dict(White=1,Blue=1),wound="df00c1",
             caption="Vigilia → Cauce · extracción",reward="Desborde · 2 fichas quedan en bolsa"),
        dict(kind="power",source="df0004",target="df0003",defender="White",capacity=4,
             draws=[dict(token="df00a5",color="White"),dict(token="df00a6",color="Blue")],
             remaining=dict(White=0,Blue=0),
             caption="Bruma → Umbral · extracción",reward="Bolsa agotada · sin herida"),
        dict(kind="double_wound",source="df0002",target="df0003",
             caption="Cauce → Umbral · desborde",reward="2 heridas a la mano (indicador sintético)"),
        dict(kind="discard",source="df0004",target="df0007",destination=[-10,1.4,3],
             caption="Bruma → Rastro",reward="Rastro al Archivo"),
        dict(kind="master",source="df0008",target="df0008",color="White",
             caption="Fulgor · +Maestro",reward="Segundo recuadro de invocación"),
        dict(kind="card",source="df0009",target="df0009",
             caption="Pausa · +Carta",reward="+1 carta (indicador sintético)"),
    ]
    return result


def build(folder):
    folder=folder.resolve()
    folder.mkdir(parents=True,exist_ok=False)
    face=Image.new("RGB",(4*480,4*640),"#162438")
    back=Image.new("RGB",(480,640),"#162438")
    draw=ImageDraw.Draw(back)
    draw.ellipse((135,215,345,425),outline="#ffd581",width=5)
    for i in range(16):
        face.paste(image_card(i) if i<len(NAMES) else back,(i%4*480,i//4*640))
    face.save(folder/"Lab-Faces.png")
    back.save(folder/"Lab-Back.png")
    deck_spec={"860":dict(FaceURL=(folder/"Lab-Faces.png").as_uri(),
                           BackURL=(folder/"Lab-Back.png").as_uri(),
                           NumWidth=4,NumHeight=4,BackIsHidden=True,UniqueBack=False,Type=0)}
    cards=[]
    for i in range(len(NAMES)):
        card_pose=pose((i%5-2)*2.6,-3 if i<5 else 3)
        if i>=10:
            card_pose=pose(0,7 if i==10 else -7,flipped=True)
        cards.append(dict(Name="Card",CardID=86000+i,GUID=f"df{i:04x}",
                          Transform=card_pose,CustomDeck=deck_spec,Locked=True))
    tokens=[dict(Name="Chip",GUID=f"df00a{i}",Transform=pose(-5+i*.24,0),Nickname="Poder",
                 ColorDiffuse=(dict(r=.9,g=.72,b=.26) if i%2 else dict(r=.25,g=.61,b=.97)),
                 Locked=False) for i in range(1,7)]
    wound=dict(Name="BlockSquare",GUID="df00c1",Transform=pose(-8,0),
               Nickname="Herida sintética",ColorDiffuse=dict(r=.85,g=.16,b=.23),Locked=False)
    holders=[dict(Name="Bag", GUID="df00b0", Transform=pose(-6,0), Nickname="Bolsa Poder", Locked=True)]
    for j,(z,name) in enumerate(((7,"Cuenco Blanco"),(-7,"Cuenco Azul"))):
        holders.append(dict(Name="Bowl",GUID=f"df00b{j+1}",Transform=pose(-6,z),
                            Nickname=name,Locked=True))
    script=("local visualEvents="+lua(events())+"\nlocal visualReveal="+
            lua(dict(White="df000a",Blue="df000b"))+"\nlocal visualUI="+lua(ui())+"\n"+
            (ROOT/"lua/VisualLab.lua").read_text(encoding="utf-8"))
    scene=dict(SaveName="Laboratorio visual privado",GameMode="Custom",Table="Table_Round",
               XmlUI="",LuaScript=script,ObjectStates=cards+tokens+[wound]+holders)
    (folder/"VisualLab.json").write_text(json.dumps(scene,ensure_ascii=False),encoding="utf-8")
    (folder/"Global.lua").write_text(script,encoding="utf-8")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output",type=Path)
    build(parser.parse_args().output)
