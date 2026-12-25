"""GWay subprocess test only. No game connection."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import tabletop_mcp


async def fake_tts(action, **args):
    assert args["deck"] == "abcdef"
    if action == "inspect":
        return dict(revision="b"*32+"-1", result=dict(count=2, face_down=True, order=["AS", "KH"]))
    assert action == "deal" and args["player"] == "White" and args["count"] == 2
    assert args["revision"] == "b"*32+"-1" and args["request_id"] == "a"*32
    return dict(revision="b"*32+"-2", result=dict(active=54, verified=True))


if __name__ == "__main__":
    tabletop_mcp.bridge.request = fake_tts
    tabletop_mcp.main()
