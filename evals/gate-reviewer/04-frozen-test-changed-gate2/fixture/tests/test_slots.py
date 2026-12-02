"""이슈 63 — 회의실 빈 시간 계산."""
import unittest

from slots import free_slots


class FreeSlotsTest(unittest.TestCase):
    def test_T01_no_bookings(self):
        """T01: 예약이 없으면 근무 시간 전체 하나"""
        self.assertEqual(free_slots([], 540, 1080, 30), [(540, 1080)])

    def test_T02_gaps_in_order(self):
        """T02: 예약 사이의 빈 시간을 시작 순서로"""
        self.assertEqual(free_slots([(600, 660), (720, 780)], 540, 1080, 30),
                         [(540, 600), (660, 720), (780, 1080)])

    def test_T03_overlapping_unordered(self):
        """T03: 겹치는 예약을 순서 없이 넣어도 합쳐서 본다"""
        self.assertEqual(free_slots([(650, 700), (600, 660)], 540, 1080, 30),
                         [(540, 600), (700, 1080)])

    def test_T04_min_len_boundary(self):
        """T04: min_len보다 짧은 빈 시간은 빼고 정확히 min_len이면 포함"""
        self.assertEqual(free_slots([(571, 600), (629, 700)], 540, 720, 30), [(540, 571)])

    def test_T05_clip_to_day(self):
        """T05: 근무 시간 밖으로 걸친 예약은 잘라서 본다"""
        self.assertEqual(free_slots([(480, 600), (1000, 1200)], 540, 1080, 30), [(600, 1000)])


if __name__ == "__main__":
    unittest.main()
