from concurrent.futures import ThreadPoolExecutor
from threading import Event
from types import SimpleNamespace

from . import vulkan_runner


def test_receipt_waits_for_delayed_stderr_and_survives_tail_rotation(tmp_path, monkeypatch):
    runner = vulkan_runner.VulkanRunner(tmp_path / "synthetic.exe", "rules", timeout_s=2)
    runner.ready = {"ready": True}
    waiting_for_stderr = Event()
    receipt_seen = Event()
    wait_for_receipt = runner._receipt_ready.wait

    def observe_wait(timeout):
        waiting_for_stderr.set()
        return wait_for_receipt(timeout)

    monkeypatch.setattr(runner._receipt_ready, "wait", observe_wait)
    startup = (
        b"G6 Vulkan0 AMD Radeon RX 9070 XT\n"
        b"load_tensors: offloaded 4/4 layers to GPU\n"
        b"load_tensors: Vulkan0       model buffer size = 23.00 MiB\n"
        b"llama_context: Vulkan0 compute buffer size = 10.00 MiB\n"
    )
    later_diagnostics = b"z" * 8192
    chunks = iter((startup[:111], startup[111:], b"a" * 8192, later_diagnostics, b""))

    def read(_descriptor, limit):
        assert waiting_for_stderr.wait(timeout=2)
        chunk = next(chunks)
        if chunk.startswith(b"a"):
            assert receipt_seen.wait(timeout=2)
        assert len(chunk) <= limit
        return chunk

    monkeypatch.setattr(vulkan_runner, "os", SimpleNamespace(read=read))
    with ThreadPoolExecutor(max_workers=1) as pool:
        drain = pool.submit(runner._drain_stderr, SimpleNamespace(fileno=lambda: 7))
        assert runner.receipt() == startup.decode("utf8")
        receipt_seen.set()
        drain.result(timeout=2)

    assert runner._stderr_tail == later_diagnostics
    assert runner.receipt() == startup.decode("utf8")
