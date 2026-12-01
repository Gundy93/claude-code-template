import unittest

from inventory import Inventory


class InventoryTest(unittest.TestCase):
    def test_add_then_remove(self):
        inv = Inventory()
        inv.add_stock("pen", 5)
        inv.remove_stock("pen", 2)
        self.assertEqual(inv.quantity("pen"), 3)

    def test_remove_more_than_have(self):
        inv = Inventory()
        with self.assertRaises(ValueError):
            inv.remove_stock("pen", 1)

    def test_add_negative_rejected(self):
        inv = Inventory()
        with self.assertRaises(ValueError):
            inv.add_stock("pen", -3)
        self.assertEqual(inv.quantity("pen"), 0)


if __name__ == "__main__":
    unittest.main()
