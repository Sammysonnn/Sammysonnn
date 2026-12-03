#!/usr/bin/env python3
"""ASTER Mind v0.1: small original implementation of online feedback learning.

No pretrained parameters, no network access, Python standard library only.
This is a contextual bandit, NOT a language model or general intelligence.
"""
import argparse
import json
import random
from pathlib import Path

class Mind:
    def __init__(self, weights=None):
        self.weights = weights if weights is not None else [[0.0]*3 for _ in range(2)]
    @staticmethod
    def features(task):
        if task not in (0,1): raise ValueError('task must be 0 or 1')
        return [1.0, float(task), 1.0-float(task)]
    def scores(self, task):
        f=self.features(task)
        return [sum(w*x for w,x in zip(row,f)) for row in self.weights]
    def choose(self, task):
        a,b=self.scores(task)
        return 0 if a>=b else 1
    def learn(self,task,action,reward,rate=0.15):
        f=self.features(task)
        prediction=self.scores(task)[action]
        error=reward-prediction
        for i,x in enumerate(f):self.weights[action][i]+=rate*error*x
    def save(self,path):
        Path(path).write_text(json.dumps({'format':'ASTER-MIND-0.1','weights':self.weights},indent=2))
    @classmethod
    def load(cls,path):
        data=json.loads(Path(path).read_text())
        if data.get('format')!='ASTER-MIND-0.1':raise ValueError('unsupported checkpoint')
        w=data['weights']
        if len(w)!=2 or any(len(r)!=3 for r in w) or any(not isinstance(x,(int,float)) for r in w for x in r):raise ValueError('invalid weights')
        return cls(w)

def outcome(task,action):
    # Toy operating-system scheduling environment:
    # task 0: latency sensitive; action 0 = prioritize interactive
    # task 1: throughput oriented; action 1 = batch processing
    return 1.0 if task==action else 0.0

def evaluate(mind):
    return sum(outcome(t,mind.choose(t)) for t in (0,1))/2

def train(mind,episodes=300,seed=16):
    rng=random.Random(seed)
    before=evaluate(mind)
    for i in range(episodes):
        task=rng.randrange(2)
        action=rng.randrange(2) if rng.random()<0.25 else mind.choose(task)
        mind.learn(task,action,outcome(task,action))
    return before,evaluate(mind)

def main():
    p=argparse.ArgumentParser();p.add_argument('--checkpoint',default='mind_checkpoint.json');p.add_argument('--episodes',type=int,default=300)
    p.add_argument('--resume',action='store_true');a=p.parse_args()
    if a.episodes<0: p.error('episodes must be nonnegative')
    mind=Mind.load(a.checkpoint) if a.resume else Mind()
    before,after=train(mind,a.episodes)
    mind.save(a.checkpoint)
    print('ASTER Mind v0.1 — toy OS scheduling learner')
    print(f'Initial accuracy: {before:.0%}; after {a.episodes} experiences: {after:.0%}')
    for t in (0,1):print(f'Task {t}: chooses action {mind.choose(t)}; expected action {t}')
    print(f'Checkpoint: {a.checkpoint}')
if __name__=='__main__':main()
