"""Validate all bundled translations with Python 3 and jsonschema."""

import json
from pathlib import Path

from jsonschema import Draft7Validator


resources = Path(__file__).resolve().parents[2] / "Resources"
schema = json.loads((resources / "Bible.schema.json").read_text(encoding="utf-8"))
Draft7Validator.check_schema(schema)
validator = Draft7Validator(schema)
files = sorted((resources / "Bibles").glob("*.json"))
if not files:
    raise SystemExit("No Bible files found in Resources/Bibles")

failed = False
for path in files:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        print(f"{path.name}: {error}")
        failed = True
        continue
    error = next(validator.iter_errors(data), None)
    if error:
        location = "/".join(map(str, error.path))
        print(f"{path.name}: /{location}: {error.message}")
        failed = True
    else:
        print(f"{path.name}: valid")

raise SystemExit(failed)
