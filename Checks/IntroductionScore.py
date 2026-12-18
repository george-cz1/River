"""Score numbered, synthetic /plan JSON responses. No network access or private logs."""
from pathlib import Path
import json
import sys

cases = json.loads(Path(__file__).with_name("IntroductionCases.json").read_text())
failures = 0
for index, case in enumerate(cases):
    try:
        reply = json.loads((Path(sys.argv[1]) / f"{index}.json").read_text())
        candidates = reply.get("candidates", [])
        checks = {
            "tasks": len(reply["tasks"]) + len(reply.get("deferred", [])) == case["tasks"],
            "topic": reply.get("nextTopic") in case["topics"],
            "evidence": all(c["subject"] == "self" and c["evidence"] in case["input"]
                            and c["kind"] in case["kinds"] for c in candidates),
            "coverage": bool(candidates) == bool(case["kinds"]),
        }
        failed = [key for key, ok in checks.items() if not ok]
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        failed = ["missing or malformed response"]
    print(index, ", ".join(failed) or "pass")
    failures += bool(failed)
print(f"{len(cases) - failures}/{len(cases)} synthetic responses passed")
sys.exit(int(failures > 0))
