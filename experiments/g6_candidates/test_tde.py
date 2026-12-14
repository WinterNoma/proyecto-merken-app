import math
import sys
import unittest
from pathlib import Path
from struct import pack
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import Mock, patch

import numpy as np

from experiments.g6_candidates import tde


def _pack_matrix(rows, cols, values):
    return pack("<II", rows, cols) + np.asarray(values, dtype="<f4").tobytes()


def _toy_head():
    width = tde._WIDTH
    weights = np.zeros(4 * width)
    weights[::width] = (0.25, -0.5, 0.25, 1.0)
    return b"".join(
        (
            pack("<4sIII", b"TDEU", 3, width, 1),
            _pack_matrix(1, 4 * width, weights),
            _pack_matrix(1, 1, [0.75]),
            _pack_matrix(1, 1, [2.0]),
            _pack_matrix(1, 1, [-1.0]),
        )
    )


class TdeTests(unittest.TestCase):
    def test_claim_head_uses_all_four_features_and_little_endian_tensors(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "universal.bin"
            path.write_bytes(_toy_head())
            head = tde._read_head(path)

        state, claim = np.zeros((2, tde._WIDTH), dtype=np.float32)
        state[0], claim[0] = 2.0, 3.0
        # Features 2, 3, 6, 1 give an affine projection of 2.25 before GELU.
        logit = 2.0 * 2.25 * 0.9877755273449553 - 1.0
        self.assertAlmostEqual(head.probability(state, claim), 1.0 / (1.0 + math.exp(-logit)))

    def test_corrupt_head_raises(self):
        good = _toy_head()
        cases = {
            "short header": (good[:9], "header is truncated"),
            "wrong version": (good[:4] + pack("<I", 2) + good[8:], "incompatible"),
            "wrong shape": (good[:16] + pack("<I", 99) + good[20:], "shape is invalid"),
            "missing weight": (good[:-1], "matrix is truncated"),
            "non-finite bias": (good[:-4] + pack("<f", math.nan), "non-finite"),
            "trailing data": (good + b"\x00", "trailing data"),
        }
        with TemporaryDirectory() as folder:
            path = Path(folder) / "universal.bin"
            for name, (data, error) in cases.items():
                with self.subTest(name=name):
                    path.write_bytes(data)
                    with self.assertRaisesRegex(ValueError, error):
                        tde._read_head(path)

    def test_decision_uses_open_abstention_bounds(self):
        for probability, verdict in ((0.35, False), (0.3501, None), (0.6499, None), (0.65, True)):
            with self.subTest(probability=probability):
                self.assertIs(tde._verdict(probability), verdict)

    def test_predict_keeps_question_order_and_only_encodes_state_once(self):
        tokenizer = Mock()
        tokenizer.encode.return_value = SimpleNamespace(ids=[0, 444, 2], attention_mask=[1, 1, 1])
        session = Mock()
        session.run.return_value = [np.zeros((1, tde._WIDTH), dtype=np.float32)]
        head = Mock()
        head.probability.side_effect = [0.99, 0.5, 0.2]
        decider = tde._Tde(session, tokenizer, head)

        self.assertEqual(
            decider.predict(
                "Quiero pintar.", ("¿Pide pintar?", "Le gusta el verde.", "¿Pide leer?")
            ),
            [True, None, False],
        )
        self.assertEqual(
            [call.args[0] for call in tokenizer.encode.call_args_list],
            [
                "query: Quiero pintar.",
                "query: Pide pintar",
                "query: Le gusta el verde.",
                "query: Pide leer",
            ],
        )
        self.assertTrue(
            all(
                call.kwargs == {"add_special_tokens": True}
                for call in tokenizer.encode.call_args_list
            )
        )
        self.assertEqual(session.run.call_count, 4)
        outputs, feed = session.run.call_args.args
        self.assertEqual(outputs, ["embedding"])
        np.testing.assert_array_equal(feed["input_ids"], [[0, 444, 2]])
        np.testing.assert_array_equal(feed["attention_mask"], [[1, 1, 1]])
        self.assertEqual(feed["input_ids"].dtype, np.dtype("int64"))
        self.assertEqual(feed["attention_mask"].dtype, np.dtype("int64"))

    def test_blank_questions_raise_and_unsupported_state_abstains(self):
        decider = tde._Tde(Mock(), Mock(), Mock())
        self.assertEqual(decider.predict("", ("¿Pide pintar?", "¿Pide leer?")), [None, None])
        self.assertEqual(decider.predict("Привет", ("¿Pide pintar?",)), [None])
        self.assertEqual(decider.predict("Quiero pintar.", ()), [])
        with self.assertRaisesRegex(ValueError, "non-empty"):
            decider.predict("", (" ¿ ? ",))
        decider.session.run.assert_not_called()

    def test_encoder_error_is_not_treated_as_abstention(self):
        tokenizer = Mock()
        tokenizer.encode.return_value = SimpleNamespace(ids=[0, 444, 2], attention_mask=[1, 1, 1])
        session = Mock()
        decider = tde._Tde(session, tokenizer, Mock())

        session.run.return_value = [np.zeros((1, tde._WIDTH - 1))]
        with self.assertRaisesRegex(ValueError, "invalid embedding"):
            decider.predict("Quiero pintar.", ("¿Pide pintar?",))
        session.run.side_effect = RuntimeError("backend failed")
        with self.assertRaisesRegex(RuntimeError, "backend failed"):
            decider.predict("Quiero pintar.", ("¿Pide pintar?",))

    def test_load_uses_local_artifacts_and_cpu_thread_limit(self):
        runtime = SimpleNamespace(InferenceSession=Mock(), SessionOptions=Mock())
        tokenizers = SimpleNamespace(Tokenizer=Mock())
        dependencies = {"onnxruntime": runtime, "tokenizers": tokenizers}
        with TemporaryDirectory() as folder, patch.dict(sys.modules, dependencies):
            path = Path(folder)
            (path / "universal.bin").write_bytes(_toy_head())
            decider = tde.load(path, threads=2)
            options = runtime.SessionOptions.return_value

        self.assertIs(decider.session, runtime.InferenceSession.return_value)
        runtime.InferenceSession.assert_called_once_with(
            str(path / "encoder_int8.onnx"),
            sess_options=options,
            providers=["CPUExecutionProvider"],
        )
        self.assertEqual((options.intra_op_num_threads, options.inter_op_num_threads), (2, 1))
        tokenizers.Tokenizer.from_file.assert_called_once_with(str(path / "tokenizer.json"))
        decider.tokenizer.no_padding.assert_called_once_with()
        decider.tokenizer.enable_truncation.assert_called_once_with(max_length=512)
