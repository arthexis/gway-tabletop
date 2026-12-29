"""Offline integration with a pinned, unmodified GWay Remote checkout."""
from dataclasses import replace
import json
import sys
from pathlib import Path
import pwd
import os
import unittest

from gway_remote.mcp_federated_catalog import catalog_from_nodes, route_provider_call
from gway_remote.mcp_node_routing import canonical_catalog
from gway_remote.mcp_source_registry import SourceRegistration
from gway_remote.mcp_source_stdio import call_source_tool, list_source_tools, SourceProtocolError
from gway_remote.mcp_source_policy import classify_source_catalog
from gway_remote.mcp_installed_providers import MANIFEST_FIELDS_V1
from provider_manifest import manifest


class Integration(unittest.TestCase):
    def test_staged_catalog(self):
        import tempfile
        from unittest.mock import patch
        import install_provider
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, HOME=tmp):
            rev = install_provider.git("rev-parse", "HEAD").decode().strip()
            root = Path(tmp)/"GWay Remote"
            root.mkdir(mode=0o700)
            meta = install_provider.prepare(rev, True)
            python = str(Path(sys.executable).resolve())
            # POSIX registry fixture only. Windows Remote owns the sidecar loader.
            reg = SourceRegistration(source_id="tabletop", revision=meta["revision"],
                                     executable=python, argv=(python,"-I","-S",str(root/"tabletop.pyz")),
                                     enabled=True, run_as=pwd.getpwuid(os.geteuid()).pw_name)
            tools = list_source_tools(reg)
            scopes = classify_source_catalog(reg, tools)
            self.assertIn("status", {t["name"] for t in scopes["read"]})
            self.assertIn("deck_deal", {t["name"] for t in scopes["execute_required"]})
            tool = next(t for t in tools if t["name"] == "deck_deal")
            with self.assertRaises(SourceProtocolError):
                call_source_tool(reg, "deck_deal", {}, tool, authorized_scope="read")

    def test_gateway(self):
        raw = manifest("a"*40, str(Path("gway-tabletop-mcp").resolve()))
        self.assertEqual(set(raw), MANIFEST_FIELDS_V1)
        raw["argv"] = tuple(raw["argv"])
        reg = SourceRegistration(**raw, enabled=True, run_as=pwd.getpwuid(os.geteuid()).pw_name)
        tools = list_source_tools(reg)
        scopes = classify_source_catalog(reg, tools)
        self.assertEqual({t["name"] for t in scopes["read"]},
                         {"table_status", "table_inventory", "notebook_read", "game_state", "events", "status", "snapshot", "deck_list", "deck_inspect"})
        self.assertEqual(len(scopes["execute_required"]), 26)
        node = "test-host"
        source = dict(provider="tabletop", node=node, revision=reg.revision,
                      status="available", tools=tools, supports_provider_read=True)
        catalog, routes = catalog_from_nodes([], {node: dict(node=node, providers=[source])})
        public, index = canonical_catalog([], catalog, routes, legacy_aliases=False)
        self.assertEqual(len(public), 35)
        for tool in public:
            self.assertTrue(tool["name"].startswith("tabletop__"))
            self.assertIn("node", tool["inputSchema"]["properties"])
        def invoke(node, request, trusted_scope):
            return request
        for name in ("table_plan","table_commit","events_since","object_inspect", "object_highlight", "editor_probe", "save_prepare", "save_verify", "reload_preview", "reload_request", "chat_announce", "notebook_write", "game_hand", "game_play", "poker_state", "poker_exchange", "diagnostics", "hand_inspect", "deck_order", "deck_deal"):
            with self.assertRaises(PermissionError):
                route_provider_call(index, "tabletop__"+name, {"node": node},
                                    authorized_scope="read", invoke=invoke)
        req = route_provider_call(index, "tabletop__deck_list", {"node": node},
                                  authorized_scope="read", invoke=invoke)
        self.assertEqual(req["arguments"], {})
        self.assertEqual(req["operation"], "provider_read")
        deal = next(t for t in tools if t["name"]=="deck_deal")
        with self.assertRaises(SourceProtocolError):
            call_source_tool(reg, "deck_deal", {}, deal, authorized_scope="read")
        # Use a fixture process that replaces only TTS I/O. Route through
        # the real selection, scope gate and rediscovery in a fresh process.
        fixture = str(Path("tests/stdio_fixture.py").resolve())
        python = str(Path(sys.executable).resolve())
        simulated = replace(reg, executable=python, argv=(python, "-I", fixture))

        def forward(target, request, trusted_scope):
            self.assertEqual(target, node)
            self.assertNotIn("node", request["arguments"])
            return call_source_tool(simulated, request["tool"], request["arguments"], None,
                                    live_catalog=True, authorized_scope=trusted_scope,
                                    expected_scope=trusted_scope)

        for tool, scope, args in [
            ("deck_inspect", "read", dict(deck="abcdef")),
            ("deck_deal", "execute", dict(deck="abcdef", count=2, player="White",
                                          request_id="a"*32, revision="b"*32+"-1")),
        ]:
            result = route_provider_call(index, "tabletop__"+tool, dict(node=node, **args),
                                         authorized_scope=scope, invoke=forward)
            self.assertFalse(result["isError"])
            receipt = json.loads(result["content"][0]["text"])
            if scope=="read":
                self.assertEqual(receipt["result"], dict(count=2, face_down=True))
            else:
                self.assertEqual(receipt["request_id"], args["request_id"])
                self.assertTrue(receipt["result"]["verified"])
                self.assertEqual(receipt["revision"], "b"*32+"-2")

        # Exercise the actual stdio execute path without ever contacting TTS.
        reply = call_source_tool(reg, "deck_deal", {}, None, authorized_scope="execute",
                                 live_catalog=True, expected_scope="execute")
        self.assertTrue(reply["isError"])
        self.assertEqual(json.loads(reply["content"][0]["text"]), {"error":"invalid_arguments"})


if __name__ == "__main__":
    unittest.main()
