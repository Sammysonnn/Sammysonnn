import tempfile
import unittest
from pathlib import Path
from mind import Mind, train, evaluate
class Tests(unittest.TestCase):
    def test_blank(self):self.assertEqual(Mind().weights,[[0.0]*3 for _ in range(2)])
    def test_learns(self):
        m=Mind();self.assertEqual(evaluate(m),.5)
        self.assertEqual(train(m)[1],1.0)
    def test_repeatable(self):
        a=Mind();b=Mind();train(a);train(b);self.assertEqual(a.weights,b.weights)
    def test_checkpoint(self):
        a=Mind();train(a)
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'mind.json';a.save(p);b=Mind.load(p)
            self.assertEqual(a.weights,b.weights)
    def test_bad_task(self):
        with self.assertRaises(ValueError):Mind().choose(2)
if __name__=='__main__':unittest.main()
