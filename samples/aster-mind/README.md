# ASTER Mind

These experiments use only Python’s standard library.

- `mind.py` trains a contextual bandit on a toy scheduling task and saves a checkpoint.
- `concepts.py` demonstrates nearest-example classification, abstention on conflicting neighbors, and checkpoint reload.

Run the demos and tests from this directory.

```sh
python mind.py
python concepts.py
python -m unittest discover -v
```
