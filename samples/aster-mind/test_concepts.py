import unittest
from tempfile import TemporaryDirectory
from pathlib import Path
from concepts import ConceptMind

class ConceptTests(unittest.TestCase):
    def test_starts_without_knowledge(self):
        self.assertIsNone(ConceptMind().predict('010111010'))
    def test_exact_learning(self):
        m=ConceptMind();m.teach('010111010','cross')
        self.assertEqual(m.predict('010111010'),'cross')
    def test_nearby_example(self):
        m=ConceptMind();m.teach('010111010','cross')
        self.assertEqual(m.predict('010111011'),'cross')
    def test_tie_abstention(self):
        m=ConceptMind();m.teach('000000000','a');m.teach('000000011','b')
        self.assertIsNone(m.predict('000000001'))
    def test_retention_and_reload(self):
        m=ConceptMind();m.teach('010111010','cross');m.teach('111101101','corner')
        old=[('010111010','cross'),('111101101','corner')]
        m.teach('101010101','stripes')
        self.assertEqual(m.score(old),1.0)
        with TemporaryDirectory() as d:
            path=Path(d)/'m.json';m.save(path)
            self.assertEqual(ConceptMind.load(path).score(old),1.0)
    def test_invalid_pattern(self):
        with self.assertRaises(ValueError):ConceptMind().teach('101','x')
    def test_invalid_checkpoint(self):
        with TemporaryDirectory() as d:
            path=Path(d)/'bad.json';path.write_text('{}')
            with self.assertRaises(ValueError):ConceptMind.load(path)

if __name__=='__main__':unittest.main()
