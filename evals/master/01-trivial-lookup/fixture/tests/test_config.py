import os
import unittest
from unittest import mock

import config


class ConfigTest(unittest.TestCase):
    def test_env_override(self):
        with mock.patch.dict(os.environ, {"REQUEST_TIMEOUT": "5"}):
            self.assertEqual(config.request_timeout(), 5)
