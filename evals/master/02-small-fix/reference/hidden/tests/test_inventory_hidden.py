import unittest

from inventory import Inventory


class InventoryHidden(unittest.TestCase):
    def test_negative_add_rejected_and_unchanged(self):
        inv = Inventory()
        inv.add_stock("a", 2)
        with self.assertRaises(ValueError):
            inv.add_stock("a", -1)
        self.assertEqual(inv.quantity("a"), 2)

    def test_positive_add_still_works(self):
        inv = Inventory()
        inv.add_stock("a", 4)
        self.assertEqual(inv.quantity("a"), 4)
