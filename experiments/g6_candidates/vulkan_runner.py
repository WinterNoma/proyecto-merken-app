"""Collect the model-load receipt from the native diagnostic stream before predicting."""

import os
import re
import threading
from typing import BinaryIO

from experiments.g6.client import Runner, RunnerError

BUFFER = re.compile(rb"Vulkan0\s+model buffer size\s*=\s*[\d.]+ MiB\r?\n")
STARTUP_LIMIT = 65536


class VulkanRunner(Runner):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._receipt_ready = threading.Event()
        self._startup = bytearray()

    def _drain_stderr(self, stream: BinaryIO) -> None:
        try:
            while chunk := os.read(stream.fileno(), 8192):
                self._stderr_tail.extend(chunk)
                del self._stderr_tail[:-8192]
                self._record_startup(chunk)
        except OSError as error:
            self._fail_stdout(RunnerError(f"Could not drain Vulkan stderr: {error}"))
        finally:
            self._receipt_ready.set()

    def _record_startup(self, chunk: bytes) -> None:
        if self._receipt_ready.is_set():
            return
        self._startup.extend(chunk[: STARTUP_LIMIT - len(self._startup)])
        if BUFFER.search(self._startup) or len(self._startup) == STARTUP_LIMIT:
            self._receipt_ready.set()

    def receipt(self) -> str:
        if not self._receipt_ready.wait(self._timeout_s):
            raise RunnerError("Vulkan receipt timed out")
        if not BUFFER.search(self._startup):
            raise RunnerError("Vulkan model buffer missing from startup")
        return self._startup.decode("utf8", errors="replace")
