"""Two loopback editor sockets and real provider subprocesses. No live TTS."""
import json
from pathlib import Path
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

import bridge
import lifecycle as lc
import tabletop as editor

SCRIPT = "function onLoad() end -- PRIVATE"
STATES = [dict(name="Global",guid="-1",script=SCRIPT,ui="")]


class Fixture(socketserver.BaseRequestHandler):
    def handle(self):
        packet = json.loads(self.request.makefile("rb").read())
        self.server.packets.append(packet)
        if packet["messageID"]==1 and self.server.error:
            if self.server.error != "drop":
                notify(dict(messageID=3,error="PRIVATE"))
        else:
            notify(dict(messageID=1,scriptStates=STATES))


def notify(data):
    with socket.create_connection((bridge.HOST,bridge.REPLY_PORT),timeout=2) as client:
        client.sendall(json.dumps(data).encode())


class Lifecycle(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name).resolve()
        self.slot = self.base/"TS_Save_91.json"
        self.root = self.base/"private"
        self.server = socketserver.TCPServer((bridge.HOST,0), Fixture)
        self.server.packets = []
        self.server.error = False
        self.addCleanup(self.server.server_close)
        thread = threading.Thread(target=self.server.serve_forever,args=(.02,),daemon=True)
        thread.start()
        self.addCleanup(self.server.shutdown)
        with socket.socket() as sock:
            sock.bind((bridge.HOST,0))
            reply = sock.getsockname()[1]
        self.enterContext(patch.multiple(bridge,GAME_PORT=self.server.server_address[1],REPLY_PORT=reply))
        self.enterContext(patch.object(lc,"root",return_value=self.root))
        self.enterContext(patch.object(lc,"check_session"))
        self.enterContext(patch("install_provider.private_acl",create=True))
        self.enterContext(patch.object(editor,"TARGETS",{"fixture":("","",editor.digest(SCRIPT.encode()))}))
        self.ticket = None
        self.copy = None

    def rpc(self, name, **args):
        program = ("import bridge,lifecycle,runpy,pathlib;"
                   f"bridge.GAME_PORT={bridge.GAME_PORT};bridge.REPLY_PORT={bridge.REPLY_PORT};"
                   f"lifecycle.root=lambda:pathlib.Path({str(self.root)!r});"
                   "runpy.run_path('tabletop_mcp.py',run_name='__main__')")
        if self.ticket:
            args.setdefault("ticket",self.ticket)
        req = dict(jsonrpc="2.0",id=1,method="tools/call",params=dict(name=name,arguments=args))
        result = subprocess.run([sys.executable,"-c",program],input=json.dumps(req)+"\n",
                                capture_output=True,text=True,timeout=10,check=True)
        self.assertNotIn("PRIVATE",result.stdout+result.stderr)
        self.assertNotIn(str(self.base),result.stdout)
        return json.loads(json.loads(result.stdout)["result"]["content"][0]["text"])

    def announce(self, message, *args, **kw):
        if message=="Ticket":
            self.ticket = args[0]
            first = self.rpc("save_prepare",request_id="a"*32)
            self.assertTrue(first["result"]["requested"])
            self.assertEqual(first,self.rpc("save_prepare",request_id="a"*32))
            self.assertEqual(self.rpc("save_prepare",request_id="b"*32)["error"],"request_conflict")
        elif message.startswith("Save a NEW"):
            self.slot.write_text(json.dumps(dict(SaveName=args[0],LuaScript=SCRIPT,ObjectStates=[])))
            notify({"messageID":6})
        elif message=="Copy verified.":
            receipt = self.rpc("save_verify")["result"]
            self.assertEqual(receipt["state"],"verified")
            self.copy = receipt["copy_id"]
            self.assertEqual(self.rpc("reload_preview",copy_id="0"*32)["error"],"forbidden")
            if not self.reload:
                self.assertEqual(self.rpc("reload_preview",copy_id=self.copy)["error"],"forbidden")
                return
            self.assertTrue(self.rpc("reload_preview",copy_id=self.copy)["result"]["eligible"])
            params = dict(copy_id=self.copy,request_id="b"*32)
            first = self.rpc("reload_request",**params)
            self.assertTrue(first["result"]["requested"])
            self.assertEqual(first,self.rpc("reload_request",**params))

    def confirm(self, prompt):
        return "RELOAD "+json.loads(self.slot.read_bytes())["SaveName"]

    def run_host(self,reload=True,confirm=None):
        self.reload = reload
        started = time.perf_counter()
        try:
            lc.host(self.slot,reload,self.announce,confirm or self.confirm)
        finally:
            print(f"TTS_SIM {self._testMethodName} elapsed_ms={(time.perf_counter()-started)*1000:.0f} "
                  f"editor_requests={len(self.server.packets)} reload_sends={len(self.writes())}")

    def writes(self):
        return [p for p in self.server.packets if p["messageID"]!=0]

    def test_probe_and_allowlist(self):
        self.assertEqual(self.rpc("editor_probe")["result"],dict(editor="responded",lua="unknown"))
        for bad in (dict(path="x"),dict(scriptStates=[]),dict(messageID=3),dict(port=123)):
            self.assertEqual(self.rpc("editor_probe",**bad)["error"],"invalid_arguments")
        self.assertEqual(self.server.packets,[{"messageID":0}])
        self.assertEqual(self.rpc("save_verify",ticket="../file")["error"],"invalid_arguments")

    def test_copy_only(self):
        self.run_host(False)
        self.assertEqual(self.writes(),[])
        with self.assertRaises(editor.Stop):
            self.run_host(False)

    def test_confirmed_reload(self):
        self.run_host()
        self.assertEqual(self.writes(),[{"messageID":1,"scriptStates":[]}])
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"reload_observed")
        self.assertEqual((self.root/self.ticket/"backup.json").read_bytes(),self.slot.read_bytes())

    def test_uncertain_no_replay(self):
        self.server.error = True
        with self.assertRaisesRegex(editor.Stop,"Outcome unknown"):
            self.run_host()
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"outcome_unknown")
        self.rpc("reload_request",copy_id=self.copy,request_id="b"*32)
        self.assertEqual(len(self.writes()),1)

    def test_changed_copy(self):
        def change(prompt):
            self.slot.write_bytes(self.slot.read_bytes()+b" ")
            return self.confirm(prompt)
        with self.assertRaises(editor.Stop):
            self.run_host(confirm=change)
        self.assertEqual(self.writes(),[])

    def test_cancel(self):
        self.run_host(confirm=lambda prompt:"NO")
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"cancelled")
        self.assertEqual(self.writes(),[])

    def test_unrelated_event(self):
        def wrong(message,*args,**kw):
            if message.startswith("Save a NEW"):
                args=("Other",)
            self.announce(message,*args,**kw)
        with self.assertRaises(editor.Stop):
            lc.host(self.slot,True,wrong,self.confirm)
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"mismatch")
        self.assertEqual(self.writes(),[])

    def test_missing_callback(self):
        self.server.error = "drop"
        with patch.object(lc,"RELOAD_WAIT",.2), self.assertRaisesRegex(editor.Stop,"Outcome unknown"):
            self.run_host()
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"outcome_unknown")
        self.assertEqual(len(self.writes()),1)
        self.assertFalse(self.rpc("reload_preview",copy_id=self.copy)["result"]["eligible"])

    def test_nested_object_and_exact_global(self):
        data = dict(SaveName="Copy",LuaScript=SCRIPT, XmlUI="<!-- inert -->",
                    ObjectStates=[{"ContainedObjects":[{"LuaScript":"PRIVATE"}]}])
        self.slot.write_text(json.dumps(data))
        baseline = editor.states(STATES)
        latest = lc.verify(self.slot,"Copy",baseline)
        self.assertFalse(lc.eligible_copy(self.slot,latest))
        data["ObjectStates"] = []
        self.slot.write_text(json.dumps(data))
        self.assertTrue(lc.eligible_copy(self.slot,lc.verify(self.slot,"Copy",baseline)))
        data["XmlUI"]="<Panel/>"
        self.slot.write_text(json.dumps(data))
        with self.assertRaises(editor.Stop):
            lc.verify(self.slot,"Copy",baseline)

    def test_expired_and_unknown(self):
        self.ticket = "d"*32
        self.assertEqual(self.rpc("save_prepare",request_id="a"*32)["error"],"ticket_unavailable")
        self.root.mkdir(mode=0o700)
        d = self.root/self.ticket
        d.mkdir(mode=0o700)
        lc.record(d/"owner",dict(created=0,reload=True))
        self.assertEqual(self.rpc("save_prepare",request_id="a"*32)["error"],"expired")
        self.assertFalse((d/"save_prepare").exists())
        self.assertEqual(self.server.packets,[])

    def test_copy_changed_during_editor_readback(self):
        original = editor.exchange
        def exchange(server):
            result = original(server)
            if self.ticket and (self.root/self.ticket/"backup.json").exists():
                self.slot.write_bytes(self.slot.read_bytes()+b" ")
            return result
        with patch.object(editor,"exchange",exchange), self.assertRaises(editor.Stop):
            self.run_host()
        self.assertEqual(self.writes(),[])
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"mismatch")

    def test_incomplete_reload_receipt(self):
        self.run_host()
        (self.root/self.ticket/"reload_observed").write_bytes(b"")
        self.assertEqual(self.rpc("save_verify")["result"]["state"],"outcome_unknown")
        self.rpc("reload_request",copy_id=self.copy,request_id="b"*32)
        self.assertEqual(len(self.writes()),1)

    def test_cli_refuses_existing_slot(self):
        saves = self.base/"My Games"/"Tabletop Simulator"/"Saves"
        saves.mkdir(parents=True)
        original = saves/"TS_Save_91.json"
        original.write_bytes(b"original")
        with patch.object(lc,"folder",return_value=self.base), patch.object(sys.stdin,"isatty",return_value=True), \
             patch.object(sys,"argv",["lifecycle.py","--slot","91","--allow-reload"]), \
             patch.object(lc,"host") as host, self.assertRaises(SystemExit):
            lc.main()
        host.assert_not_called()
        self.assertEqual(original.read_bytes(),b"original")
        self.assertEqual(self.server.packets,[])
