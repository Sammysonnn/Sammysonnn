"""Standalone adaptation of the FAIT daily research split for synthetic data."""

from datetime import date, timedelta
from typing import Iterable


def partition_sessions(sessions: Iterable[date]) -> dict[date, str]:
    dates = sorted(set(sessions))
    count = len(dates)
    boundaries = (0, count * 3 // 5, count * 4 // 5, count)
    names = ("research", "calibration", "out_of_sample")
    purge_sessions = 5
    assignments = {}

    for name, start, stop in zip(names, boundaries[:-1], boundaries[1:]):
        if stop - start <= purge_sessions:
            raise ValueError("Each window needs more than five distinct sessions.")
        for index in range(start, stop):
            label = "purged" if index >= stop - purge_sessions else name
            assignments[dates[index]] = label

    return assignments


def synthetic_sessions(count: int) -> list[date]:
    start = date(2025, 1, 1)
    return [start + timedelta(days=offset) for offset in range(count)]


if __name__ == "__main__":
    from collections import Counter

    print(dict(Counter(partition_sessions(synthetic_sessions(100)).values())))
