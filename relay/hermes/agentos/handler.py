"""Hermes gateway hook that forwards events to the Agent OS relay.

Runs `agentos hook hermes` with the event as JSON on stdin and never lets a
relay problem affect the agent.
"""

import json
import subprocess


def handle(event, context=None):
    payload = {"event": event, "context": context or {}}
    try:
        subprocess.run(
            ["agentos", "hook", "hermes"],
            input=json.dumps(payload, default=str).encode(),
            timeout=5,
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:  # noqa: BLE001 - never break the agent
        pass
