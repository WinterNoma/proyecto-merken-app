from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest import TestCase
from unittest.mock import MagicMock, Mock, call, patch
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

import numpy as np

from experiments.g6_candidates import laya_task


class LayaTaskTest(TestCase):
    def setUp(self) -> None:
        self.folder = Path(self.enterContext(TemporaryDirectory()))
        self.model_path = self.folder / "laya_s256.task"
        self.embeddings = np.arange(48, dtype="<f2").reshape(24, 2)
        self.enterContext(patch.object(laya_task, "_EMBEDDING_SHAPE", self.embeddings.shape))

        self.tokenizer = Mock()
        self.tokenizer.encode.side_effect = self._encode_fixture
        tokenizer_module = SimpleNamespace(
            Tokenizer=SimpleNamespace(from_buffer=Mock(return_value=self.tokenizer)),
        )
        self.inputs = {name: Mock() for name in laya_task._INPUTS}
        self.outputs = {name: Mock() for name in laya_task._OUTPUTS}
        self.model = MagicMock()
        self.model.__enter__.return_value = self.model
        self.model.create_input_buffer_by_name.side_effect = lambda _, key: self.inputs[key]
        self.model.create_output_buffer_by_name.side_effect = lambda _, key: self.outputs[key]
        self.from_file = Mock(side_effect=self._open_graph)
        self.cpu = object()
        self.cpu_options = Mock()
        self.options = Mock()
        litert_module = SimpleNamespace(
            CompiledModel=SimpleNamespace(from_file=self.from_file),
            CpuOptions=self.cpu_options,
            HardwareAccelerator=SimpleNamespace(CPU=self.cpu),
            Options=self.options,
        )
        self.enterContext(
            patch.dict(
                "sys.modules",
                {"ai_edge_litert.compiled_model": litert_module, "tokenizers": tokenizer_module},
            )
        )

    def _write_bundle(self, *, compression: int = ZIP_STORED) -> None:
        with ZipFile(self.model_path, "w") as bundle:
            bundle.writestr("tokenizer.json", "invented tokenizer")
            bundle.writestr("calibration.json", '{"temperature_by_options": {"noul:2": 3.6}}')
            bundle.writestr("model.tflite", "invented graph")
            bundle.writestr(
                "token_embeddings_fp16.bin", self.embeddings.tobytes(), compress_type=compression
            )

    def _encode_fixture(self, text: str, *, add_special_tokens: bool) -> SimpleNamespace:
        self.assertFalse(add_special_tokens)
        tokens = {
            " false: no, the statement does not hold": [9],
            " true: yes, the statement holds": [10],
            "noul question: El usuario pide ver su historial.": [15],
            "noul question: El usuario pide borrar su cuenta.": [16],
            "Quiero ver mi historial.": [19, 20],
        }
        return SimpleNamespace(ids=tokens[text])

    def _open_graph(self, path: str, *, options: object) -> MagicMock:
        self.assertEqual(Path(path).read_bytes(), b"invented graph")
        self.assertIs(options, self.options.return_value)
        return self.model

    def _load_task(self) -> laya_task.LayaTask:
        self._write_bundle()
        task = laya_task.load(self.folder, threads=3)
        self.addCleanup(task.close)
        return task

    def test_load_and_close_use_cpu_resources_and_leave_the_bundle(self) -> None:
        task = self._load_task()
        graph_path = Path(self.from_file.call_args.args[0])
        self.assertEqual(graph_path.parent.parent, self.folder)
        self.assertTrue(graph_path.is_file())
        self.cpu_options.assert_called_once_with(num_threads=3)
        self.options.assert_called_once_with(
            hardware_accelerators=self.cpu, cpu_options=self.cpu_options.return_value
        )

        task.close()

        for tensor in (*self.inputs.values(), *self.outputs.values()):
            tensor.destroy.assert_called_once_with()
        self.model.__exit__.assert_called_once()
        self.assertEqual(list(self.folder.iterdir()), [self.model_path])
        with self.assertRaisesRegex(RuntimeError, "closed"):
            task.predict("", ("Una condición.",))

    def test_missing_or_compressed_bundle_fails_before_creating_the_runtime(self) -> None:
        with self.assertRaisesRegex(FileNotFoundError, "laya_s256.task"):
            laya_task.load(self.folder, threads=1)
        self._write_bundle(compression=ZIP_DEFLATED)
        with self.assertRaisesRegex(ValueError, "embedding table must be stored"):
            laya_task.load(self.folder, threads=1)
        self.from_file.assert_not_called()
        self.assertEqual(list(self.folder.iterdir()), [self.model_path])

    def test_predict_preserves_order_packing_markers_and_padding(self) -> None:
        task = self._load_task()
        positive = np.full(256, 100.0, dtype=np.float32)
        negative = positive.copy()
        positive[[3, 5]], negative[[3, 5]] = (-2.0, 4.0), (5.0, -3.0)
        self.outputs["token_logits"].read.side_effect = (positive, negative)

        decisions = task.predict(
            "Quiero ver mi historial.",
            ("El usuario pide ver su historial.", "El usuario pide borrar su cuenta."),
        )

        self.assertEqual(decisions, [True, False])
        expected_ids = [2, 15, 1, 4, 9, 4, 10, 1, 19, 20, 1] + [0] * 245
        first_embeds = self.inputs["inputs_embeds"].write.call_args_list[0].args[0]
        np.testing.assert_array_equal(first_embeds, self.embeddings[[expected_ids]])
        self.assertEqual(first_embeds.dtype, np.float32)
        expected_mask = [[1.0] * 11 + [0.0] * 245]
        np.testing.assert_array_equal(
            self.inputs["attention_mask"].write.call_args.args[0], expected_mask
        )
        np.testing.assert_array_equal(
            self.inputs["qtype_onehot"].write.call_args.args[0], [[0, 0, 1]]
        )
        self.assertEqual(
            self.model.run_by_name.call_args_list,
            [call("serving_default", self.inputs, self.outputs)] * 2,
        )

    def test_pack_sanitizes_mask_and_truncates_context_on_the_right(self) -> None:
        tokenizer = Mock()
        tokenizer.encode.return_value = SimpleNamespace(ids=[15])
        ids, markers = laya_task._pack(tokenizer, list(range(5, 400)), "¿<mask>?", ([9], [10]))

        tokenizer.encode.assert_called_once_with("noul question: ¿ ?", add_special_tokens=False)
        self.assertEqual(markers, (3, 5))
        self.assertEqual(ids, [2, 15, 1, 4, 9, 4, 10, 1, *range(5, 252), 1])

        tokenizer.encode.return_value = SimpleNamespace(ids=[15] * 400)
        with self.assertRaisesRegex(ValueError, "option-marker budget"):
            laya_task._pack(tokenizer, [], "Una condición larga.", ([9], [10]))

    def test_boolean_decisions_follow_small_logit_differences_and_break_ties_false(self) -> None:
        task = self._load_task()
        text = "Quiero ver mi historial."
        conditions = ("El usuario pide ver su historial.",)

        for false_score, true_score, expected in ((1e-8, 0, False), (0, 1e-8, True), (0, 0, False)):
            with self.subTest(false_score=false_score, true_score=true_score):
                logits = np.zeros(256, dtype=np.float32)
                logits[[3, 5]] = (false_score, true_score)
                self.outputs["token_logits"].read.return_value = logits
                self.assertEqual(task.predict(text, conditions), [expected])

    def test_runtime_errors_and_non_finite_scores_propagate(self) -> None:
        task = self._load_task()
        args = ("Quiero ver mi historial.", ("El usuario pide ver su historial.",))
        self.model.run_by_name.side_effect = RuntimeError("native failure")
        with self.assertRaisesRegex(RuntimeError, "native failure"):
            task.predict(*args)

        self.model.run_by_name.side_effect = None
        self.outputs["token_logits"].read.return_value = np.full(256, np.nan, dtype=np.float32)
        with self.assertRaisesRegex(RuntimeError, "non-finite"):
            task.predict(*args)
