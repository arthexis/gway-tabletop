"""Native stdio packaging acceptance. Never point this test at a real editor."""
import asyncio
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

import install_provider as installer


@unittest.skipUnless(os.environ.get("GITHUB_ACTIONS") == "true" and
                     os.environ.get("TABLETOP_ISOLATED_RUNNER") == "yes",
                     "requires a disposable hosted runner without TTS")
class NativeProvider(unittest.IsolatedAsyncioTestCase):
    async def test_install_and_probe(self):
        rev = installer.git("rev-parse", "HEAD").decode().strip()
        with tempfile.TemporaryDirectory(prefix="Mesa Álvarez ") as tmp:
            home = Path(tmp).resolve()
            env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), LOCALAPPDATA=str(home))
            cmd = [sys.executable, "-I", "-S", str(installer.SOURCE/"install_provider.py"),
                   "--revision", rev]

            def run(*args, ok=True):
                result = subprocess.run(cmd+list(args), cwd=home, env=env,
                                        capture_output=True, timeout=20)
                if not ok:
                    self.assertNotEqual(result.returncode, 0)
                    return
                self.assertEqual(result.returncode, 0, result.stderr)
                return json.loads(result.stdout)

            run("--revision", "0"*40, "--install", ok=False)
            preview = run()
            self.assertEqual(list(home.iterdir()), [])
            run("--install", ok=False)
            root = home/"GWay Remote"
            root.mkdir(mode=0o700)
            manifest = run("--install")
            self.assertEqual(manifest, preview)
            self.assertEqual(set(manifest), {"revision","sha256"})
            self.assertEqual(manifest["revision"], rev)
            app = root/"tabletop.pyz"
            import hashlib
            self.assertEqual(manifest["sha256"],hashlib.sha256(app.read_bytes()).hexdigest())
            argv = [sys.executable, "-I", "-S", str(app)]
            with zipfile.ZipFile(app) as archive:
                self.assertEqual(set(archive.namelist()), {"__main__.py","bridge.py","tabletop_mcp.py","tabletop.py","lifecycle.py"})
            candidate = app.with_name("tabletop.json")
            self.assertEqual(json.loads(candidate.read_bytes()), manifest)
            stamp = app.stat().st_mtime_ns
            self.assertEqual(run("--install"), manifest)
            self.assertEqual(app.stat().st_mtime_ns, stamp)
            (home/"bridge.py").write_text("raise RuntimeError('untrusted cwd')")
            proc_env = {k:v for k,v in os.environ.items() if k.upper() in
                        ("SYSTEMROOT","WINDIR","TEMP","TMP","LANG")}
            proc_env["PYTHONPATH"] = str(home)

            async def call(method, **params):
                proc = await asyncio.create_subprocess_exec(
                    *argv, cwd=home, env=proc_env, stdin=subprocess.PIPE,
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                frames = [
                    dict(jsonrpc="2.0",id=0,method="initialize",params={}),
                    dict(jsonrpc="2.0",method="notifications/initialized"),
                    dict(jsonrpc="2.0",id=1,method=method,params=params)]
                try:
                    raw, err = await asyncio.wait_for(
                        proc.communicate("".join(json.dumps(frame)+"\n" for frame in frames).encode()), 15)
                finally:
                    if proc.returncode is None:
                        proc.kill()
                        await proc.wait()
                self.assertEqual((proc.returncode,err),(0,b""))
                hello, reply = map(json.loads, raw.splitlines())
                self.assertEqual(hello["result"]["protocolVersion"],"2025-03-26")
                return reply["result"]

            async def status(**args):
                result = await call("tools/call",name="status",arguments=args)
                return json.loads(result["content"][0]["text"])

            catalog = (await call("tools/list"))["tools"]
            self.assertEqual(len(catalog), 35)
            sys.path.insert(0, str(installer.SOURCE/"native-contract"))
            self.addCleanup(sys.path.pop, 0)
            from gway_remote import native_node as node
            registration, = node.registrations(root)
            self.assertEqual(registration.revision, rev)
            self.assertEqual(registration.argv, tuple(argv))
            request = dict(node="test-node",request_id="b"*32,operation="provider_list")
            def remote(**changes):
                return node.dispatch(root, "test-node", {**request, **changes})["result"]
            listing = remote()["providers"][0]["tools"]
            self.assertEqual(len(listing), len(catalog))
            for tool in ("table_plan","table_commit","events_since","object_inspect","object_highlight","chat_announce","notebook_write","save_prepare","reload_request"):
                with self.assertRaises(node.NodeProviderError):
                    remote(operation="provider_read",provider="tabletop",tool=tool,arguments={})
            probe = next(t for t in catalog if t["name"]=="status")
            self.assertTrue(probe["annotations"]["readOnlyHint"])
            self.assertFalse(probe["inputSchema"]["additionalProperties"])
            self.assertEqual((await status(game_port=1))["error"], "invalid_arguments")
            self.assertEqual((await status(lua="return 1"))["error"], "invalid_arguments")
            packets = []
            async def fake(reader,writer):
                packet = json.loads(await reader.read())
                packets.append(packet)
                writer.close()
                if len(packets)==1:
                    return  # No callback. Must not claim a stopped engine.
                q = packet["customMessage"]
                _, callback = await asyncio.open_connection("127.0.0.1",39998)
                response = dict(messageID=4,customMessage=dict(q,action="pong"))
                callback.write(json.dumps(response).encode())
                await callback.drain()
                callback.close()
                await callback.wait_closed()

            async with await asyncio.start_server(fake,"127.0.0.1",39999):
                self.assertEqual((await status())["error"], "provider_unavailable")
                ready = await status()
                self.assertIs(ready["connected"],True)
                routed = await asyncio.to_thread(remote, operation="provider_read",
                                                  provider="tabletop", tool="status", arguments={})
                self.assertIs(json.loads(routed["content"][0]["text"])["connected"], True)
                if os.name == "nt":
                    self.assertIn(ready["session"],("locked","unlocked","unknown","unavailable"))
            self.assertIs((await status())["connected"], False)
            self.assertEqual(len(packets),3)
            for packet in packets:
                self.assertEqual(packet["messageID"],2)
                q = packet["customMessage"]
                self.assertEqual(set(q),{"protocol","request_id","action"})
                self.assertEqual(q["action"],"ping")
                self.assertEqual(q["protocol"],"gway-tabletop/1")
            self.assertNotEqual(packets[0]["customMessage"]["request_id"],
                                packets[1]["customMessage"]["request_id"])
            candidate.write_text(json.dumps(dict(manifest,sha256="0"*64)))
            with self.assertRaises(ValueError):
                node.registrations(root)
            candidate.write_bytes(b"conflict")
            run("--install",ok=False)
            self.assertEqual(candidate.read_bytes(),b"conflict")
            self.assertEqual(app.stat().st_mtime_ns,stamp)
            run("--uninstall",ok=False)
            self.assertTrue(app.exists())
            candidate.unlink()
            self.assertEqual(run("--install"), manifest)  # resume after interrupted publish
            other = root/"unrelated"
            other.write_bytes(b"keep")
            for _ in range(2):
                run("--uninstall")
                self.assertFalse(candidate.exists() or app.exists())
            self.assertEqual(other.read_bytes(),b"keep")
            self.assertEqual(run("--install"), manifest)


class SessionPolicy(unittest.IsolatedAsyncioTestCase):
    async def test_gate(self):
        from unittest.mock import patch
        import tabletop_mcp as mcp

        async def call(name, states):
            req = dict(jsonrpc="2.0", id=1, method="tools/call", params={"name":name})
            msg = await mcp.dispatch(req, session_check=iter(states).__next__)
            return json.loads(msg["result"]["content"][0]["text"])

        with patch("tabletop_mcp.invoke") as invoke:
            for state in ("unavailable","locked","unknown"):
                for name in ("snapshot","deck_deal","hand_inspect"):
                    self.assertEqual(await call(name,[state]),{"error":"session_unavailable"})
            invoke.assert_not_called()
            invoke.return_value = {"connected":True}
            self.assertEqual(await call("status",["locked"]),{"connected":True,"session":"locked"})
            invoke.return_value = {"result":"SECRET"}
            self.assertEqual(await call("hand_inspect",["unlocked","locked"]),
                             {"error":"session_unavailable"})
            self.assertEqual(await call("deck_deal",["unlocked","unknown"]),
                             {"error":"outcome_unknown"})
