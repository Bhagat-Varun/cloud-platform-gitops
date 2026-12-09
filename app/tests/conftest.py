from __future__ import annotations

import os
import sys
from pathlib import Path

# Ensure `import main` works when pytest is invoked from the repository root.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

# Deterministic build metadata for tests. These must be set before main is imported.
os.environ.setdefault("REDIS_URL", "redis://localhost:6379/0")
os.environ.setdefault("POD_NAME", "test-pod")
os.environ.setdefault("GIT_SHA", "abc123def456")
os.environ.setdefault("APP_VERSION", "1.0.0")
os.environ.setdefault("LOG_LEVEL", "WARNING")
