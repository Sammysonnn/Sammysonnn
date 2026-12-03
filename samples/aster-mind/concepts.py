#!/usr/bin/env python3
"""ASTER Mind concept-memory experiment, v0.2.

Untrained nearest-example learner. A feedback label creates a new memory.
Predicts by shortest Hamming distance; ties abstain, not silently guess.
This is deliberately NOT a general intelligence or novel ML breakthrough.
"""
import json
from pathlib import Path

class ConceptMind:
    def __init__(self, examples=None):
        self.examples = list(examples or [])

    def teach(self, pattern, label):
        pattern=self._check(pattern)
        if not isinstance(label,str) or not label.strip():
            raise ValueError('label must be nonempty text')
        self.examples.append({'pattern':pattern,'label':label})

    @staticmethod
    def _check(pattern):
        if not isinstance(pattern,str) or len(pattern)!=9 or set(pattern)-{'0','1'}:
            raise ValueError('pattern must contain exactly nine binary digits')
        return pattern

    def predict(self, pattern):
        pattern=self._check(pattern)
        if not self.examples:
            return None
        distances=[sum(a!=b for a,b in zip(pattern,e['pattern'])) for e in self.examples]
        best=min(distances)
        labels={e['label'] for e,d in zip(self.examples,distances) if d==best}
        return next(iter(labels)) if len(labels)==1 else None

    def score(self, cases):
        cases=list(cases)
        return sum(self.predict(pattern)==label for pattern,label in cases)/len(cases) if cases else 0.0

    def save(self,path):
        Path(path).write_text(json.dumps({'format':'ASTER-CONCEPTS-0.2','examples':self.examples},indent=2))

    @classmethod
    def load(cls,path):
        obj=json.loads(Path(path).read_text())
        if obj.get('format')!='ASTER-CONCEPTS-0.2' or not isinstance(obj.get('examples'),list):
            raise ValueError('unsupported or invalid checkpoint')
        mind=cls()
        for item in obj['examples']:
            if not isinstance(item,dict):raise ValueError('invalid example')
            mind.teach(item['pattern'],item['label'])
        return mind

def demo():
    from tempfile import TemporaryDirectory
    mind=ConceptMind()
    old=[('010111010','cross'),('111101101','corner')]
    new=[('111010111','hourglass'),('101010101','stripes')]
    print('Before teaching:',mind.score(old))
    for pattern,label in old:mind.teach(pattern,label)
    print('After teaching two concepts:',mind.score(old))
    for pattern,label in new:mind.teach(pattern,label)
    print('After learning two more, old retention:',mind.score(old))
    print('New concepts:',mind.score(new))
    with TemporaryDirectory() as directory:
        path=Path(directory)/'mind.json'
        mind.save(path)
        assert ConceptMind.load(path).score(old+new)==1.0
        print('Checkpoint reload: passed')
    print('Unseen pattern (may be incorrect):',mind.predict('000000000'))

if __name__=='__main__':demo()
