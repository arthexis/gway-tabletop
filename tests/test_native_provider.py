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
            manifest = run("--install")
            self.assertEqual(manifest, preview)
            self.assertEqual(set(manifest), {"revision","source_id","executable","argv"})
            self.assertEqual(manifest["source_id"], "tabletop")
            self.assertEqual(manifest["revision"], rev)
            argv = manifest["argv"]
            self.assertEqual(argv[:3], [str(Path(sys.executable).resolve()), "-I", "-S"])
            app = Path(argv[3])
            self.assertTrue(app.is_relative_to(home))
            with zipfile.ZipFile(app) as archive:
                self.assertEqual(set(archive.namelist()), {"__main__.py","bridge.py","tabletop_mcp.py"})
            candidate = app.with_name("candidate.json")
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
                frame = dict(jsonrpc="2.0", id=1, method=method, params=params)
                try:
                    raw, err = await asyncio.wait_for(
                        proc.communicate((json.dumps(frame)+"\n").encode()), 15)
                finally:
                    if proc.returncode is None:
                        proc.kill()
                        await proc.wait()
                self.assertEqual((proc.returncode,err),(0,b""))
                return json.loads(raw)["result"]

            async def status(**args):
                result = await call("tools/call",name="status",arguments=args)
                return json.loads(result["content"][0]["text"])

            catalog = (await call("tools/list"))["tools"]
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
                self.assertEqual(await status(), {"connected":True})
            self.assertEqual(await status(), {"connected":False})
            self.assertEqual(len(packets),2)
            for packet in packets:
                self.assertEqual(packet["messageID"],2)
                q = packet["customMessage"]
                self.assertEqual(set(q),{"protocol","request_id","action"})
                self.assertEqual(q["action"],"ping")
                self.assertEqual(q["protocol"],"gway-tabletop/1")
            self.assertNotEqual(packets[0]["customMessage"]["request_id"],
                                packets[1]["customMessage"]["request_id"])
            candidate.write_bytes(b"conflict")
            run("--install",ok=False)
            self.assertEqual(candidate.read_bytes(),b"conflict")
            self.assertEqual(app.stat().st_mtime_ns,stamp)
