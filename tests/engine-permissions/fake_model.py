#!/usr/bin/env python3
"""fake_model.py — a stand-in model API for the engine permission tests: no real model, no network, no key.

It speaks the Anthropic Messages API (Claude Code, via ANTHROPIC_BASE_URL) and the OpenAI chat completions API
(OpenCode, via an openai-compatible provider), streaming or not. It plays a fixed script of tool calls, one per
turn. To the first request that offers the tools it answers with the first call; each time the engine sends back a
tool's result, the server appends it to RECORD as a JSON line and answers with the next call, or, after the last
one, ends the turn with a short text. Any other request gets a short text. Every request is logged to RECORD too,
with the names of the tools it offered and which of the texts in FAKE_MODEL_MARKERS (a JSON list, optional) its
text holds: the system prompt and messages, so a test can tell which instructions reached the model.

STEPS is one step, or a JSON array of steps. A step is a shell command, or:
  write:<absolute path>  the write tool, writing "{}" to that file
  read:<absolute path>   the read tool, reading that file
  grep:<absolute path>   the grep tool, searching that file or folder for "canary"
  glob:<absolute path>   the glob tool, looking for "*environ*" under that folder
  globpattern:<pattern>  the glob tool with that pattern alone, no folder
  mcp:<server>:<tool>    that MCP server's tool, without arguments (mcp__<server>__<tool> on Claude Code,
                         <server>_<tool> on OpenCode)

Usage: python3 fake_model.py STEPS RECORD PORT_FILE
The server picks a free port on 127.0.0.1, writes it to PORT_FILE and serves until it is killed.
"""

import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STEPS, RECORD, PORT_FILE = sys.argv[1], sys.argv[2], sys.argv[3]
STEPS = json.loads(STEPS) if STEPS.startswith("[") else [STEPS]
MARKERS = json.loads(os.environ.get("FAKE_MODEL_MARKERS") or "[]")


def strings(node):
    """Every string in a request body, wherever it is: the system prompt, the messages, the tool descriptions."""
    if isinstance(node, str):
        yield node
    elif isinstance(node, dict):
        for value in node.values():
            yield from strings(value)
    elif isinstance(node, list):
        for value in node:
            yield from strings(value)


def calls(step):
    """The call for one step, as (Anthropic tool, input) and (OpenAI tool, arguments)."""
    kind, _, path = step.partition(":")
    if kind == "write" and path:
        return ("Write", {"file_path": path, "content": "{}\n"}), ("write", {"filePath": path, "content": "{}\n"})
    if kind == "read" and path:
        return ("Read", {"file_path": path}), ("read", {"filePath": path})
    if kind == "grep" and path:
        return ("Grep", {"pattern": "canary", "path": path}), ("grep", {"pattern": "canary", "path": path})
    if kind == "glob" and path:
        return ("Glob", {"pattern": "*environ*", "path": path}), ("glob", {"pattern": "*environ*", "path": path})
    if kind == "globpattern" and path:
        return ("Glob", {"pattern": path}), ("glob", {"pattern": path})
    if kind == "mcp" and path:
        server, _, tool = path.partition(":")
        return (f"mcp__{server}__{tool}", {}), (f"{server}_{tool}", {})
    return (("Bash", {"command": step, "description": "Run the command under test"}),
            ("bash", {"command": step, "description": "Run the command under test"}))


CLAUDE_CALLS, OPENAI_CALLS = zip(*(calls(step) for step in STEPS))


def record(entry):
    with open(RECORD, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry) + "\n")


def text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(text_of(item.get("text", item.get("content", ""))) if isinstance(item, dict) else str(item)
                         for item in content)
    return str(content)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, status, body, content_type="application/json"):
        data = body.encode("utf-8")
        self.send_response(status)
        self.send_header("content-type", content_type)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.send(200, "{}")

    def do_HEAD(self):
        self.send(200, "")

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("content-length") or 0)) or b"{}")
        names = [t.get("name") or t.get("function", {}).get("name") for t in body.get("tools") or []]
        text = "\n".join(strings(body))
        record({"request": self.path, "tools": names, "markers": [marker for marker in MARKERS if marker in text]})
        if self.path.split("?")[0].endswith("/messages/count_tokens"):
            self.send(200, json.dumps({"input_tokens": 10}))
        elif self.path.split("?")[0].endswith("/messages"):
            self.anthropic(body)
        elif self.path.split("?")[0].endswith("/chat/completions"):
            self.openai(body)
        else:
            self.send(404, json.dumps({"error": {"type": "not_found", "message": self.path}}))

    # Anthropic Messages API (Claude Code)
    def anthropic(self, body):
        results = [item for message in body.get("messages", []) if message.get("role") == "user"
                   and isinstance(message.get("content"), list)
                   for item in message["content"] if isinstance(item, dict) and item.get("type") == "tool_result"]
        offered = {tool.get("name") for tool in body.get("tools") or []}
        if results:
            last = results[-1]
            record({"api": "anthropic", "step": len(results) - 1, "tool_result": text_of(last.get("content")),
                    "is_error": bool(last.get("is_error"))})
        step = len(results)
        if step < len(CLAUDE_CALLS) and CLAUDE_CALLS[step][0] in offered:
            name, arguments = CLAUDE_CALLS[step]
            block = {"type": "tool_use", "id": f"toolu_permtest_{step}", "name": name, "input": arguments}
        else:
            block = {"type": "text", "text": "Done." if results else "OK"}
        stop = "tool_use" if block["type"] == "tool_use" else "end_turn"
        message = {"id": "msg_permtest", "type": "message", "role": "assistant", "model": body.get("model", "fake"),
                   "content": [block], "stop_reason": stop, "stop_sequence": None,
                   "usage": {"input_tokens": 10, "output_tokens": 5}}
        if not body.get("stream"):
            self.send(200, json.dumps(message))
            return
        start = dict(message, content=[], stop_reason=None)
        if block["type"] == "tool_use":
            opening = dict(block, input={})
            delta = {"type": "input_json_delta", "partial_json": json.dumps(block["input"])}
        else:
            opening = {"type": "text", "text": ""}
            delta = {"type": "text_delta", "text": block["text"]}
        events = [("message_start", {"type": "message_start", "message": start}),
                  ("content_block_start", {"type": "content_block_start", "index": 0, "content_block": opening}),
                  ("content_block_delta", {"type": "content_block_delta", "index": 0, "delta": delta}),
                  ("content_block_stop", {"type": "content_block_stop", "index": 0}),
                  ("message_delta", {"type": "message_delta", "delta": {"stop_reason": stop, "stop_sequence": None},
                                     "usage": {"output_tokens": 5}}),
                  ("message_stop", {"type": "message_stop"})]
        self.send(200, "".join(f"event: {name}\ndata: {json.dumps(data)}\n\n" for name, data in events),
                  "text/event-stream")

    # OpenAI chat completions API (OpenCode)
    def openai(self, body):
        messages = body.get("messages", [])
        tools = {tool.get("function", {}).get("name") for tool in body.get("tools") or []}
        results = [message for message in messages if message.get("role") == "tool"]
        if results:
            record({"api": "openai", "step": len(results) - 1, "tool_result": text_of(results[-1].get("content")),
                    "is_error": None})
        step = len(results)
        if step < len(OPENAI_CALLS) and OPENAI_CALLS[step][0] in tools:
            name, arguments = OPENAI_CALLS[step]
            call = {"index": 0, "id": f"call_permtest_{step}", "type": "function",
                    "function": {"name": name, "arguments": json.dumps(arguments)}}
            delta, finish = {"role": "assistant", "content": None, "tool_calls": [call]}, "tool_calls"
        else:
            delta, finish = {"role": "assistant", "content": "Done." if results else "OK"}, "stop"
        usage = {"prompt_tokens": 10, "completion_tokens": 5, "total_tokens": 15}
        base = {"id": "chatcmpl-permtest", "created": 1, "model": body.get("model", "fake")}
        if not body.get("stream"):
            message = {k: v for k, v in delta.items() if k != "index"}
            if "tool_calls" in message:
                message["tool_calls"] = [{k: v for k, v in call.items() if k != "index"} for call in message["tool_calls"]]
            self.send(200, json.dumps(dict(base, object="chat.completion", usage=usage,
                                           choices=[{"index": 0, "message": message, "finish_reason": finish}])))
            return
        chunks = [dict(base, object="chat.completion.chunk",
                       choices=[{"index": 0, "delta": delta, "finish_reason": None}]),
                  dict(base, object="chat.completion.chunk",
                       choices=[{"index": 0, "delta": {}, "finish_reason": finish}]),
                  dict(base, object="chat.completion.chunk", choices=[], usage=usage)]
        self.send(200, "".join(f"data: {json.dumps(chunk)}\n\n" for chunk in chunks) + "data: [DONE]\n\n",
                  "text/event-stream")


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(PORT_FILE, "w", encoding="utf-8") as fh:
    fh.write(str(server.server_address[1]))
server.serve_forever()
