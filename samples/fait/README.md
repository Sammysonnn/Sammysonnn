# FAIT research split

This standalone adaptation of the FAIT daily partition logic uses synthetic dates and Python’s standard library. It deduplicates observation dates globally, assigns them to chronological 60/20/20 windows, and marks the last five dates of each window as purged. This illustrates the research split and the buffer used to avoid carrying forward-looking labels across the evaluation boundary. The full project separately calculates labels and checks their horizon dates.

Run from this directory.

```sh
python partition_demo.py
python -m unittest discover -v
```
