"""Keep the DCMAC clock-buffer clear exception confined to reviewed coverage pins."""
import importlib.util
from pathlib import Path
import unittest

REPO = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location(
    'dcmac_validator', REPO / 'esnet-fpga-library/scripts/vivado/validation/validate_build.py')
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

PINS = [f'i_xilinx_alveo_versal_shell/dcmac_wrapper_0/g_gt[{quad}].i_mbufg_gt_{direction}/CLR'
        for quad in range(2) for direction in ('rx', 'tx')]


def coverage(pins=PINS):
    count = len(pins)
    return (f'3. checking pulse_width_clock ({count})\n------------------------\n'
            f'There are {count} register/latch pins which need pulse_width check. (LOW)\n\n'
            + '\n'.join(pins) + '\n')


class DcmacGtClearCoverageWaiverTests(unittest.TestCase):
    def setUp(self):
        self.waivers = v.load_waivers([REPO / 'cfg/validation/av80.json'])

    def test_reviewed_four_pin_section_is_waived(self):
        active, waived, _ = v.apply_waivers(v.coverage_findings(coverage()),
                                          self.waivers, 'av80.esnet_shell')
        self.assertFalse(active)
        self.assertEqual(len(waived), 1)
        self.assertEqual(waived[0]['count'], 4)
        self.assertEqual(waived[0]['waiver'], 'dcmac-gt-buffer-clear-pulse-width-coverage')

    def test_changed_count_pins_and_hierarchy_remain_visible(self):
        damaged = [PINS[:-1], PINS + ['i_core/CLK'],
                   [p.replace('/CLR', '/I') for p in PINS],
                   [p.replace('/CLR', '/CLRB_LEAF') for p in PINS],
                   [p.replace('g_gt[1]', 'g_gt[2]') for p in PINS],
                   [p.replace('dcmac_wrapper_0', 'unreviewed_wrapper') for p in PINS],
                   [PINS[0]] * 4]
        for pins in damaged:
            with self.subTest(pins=pins):
                active, waived, _ = v.apply_waivers(v.coverage_findings(coverage(pins)),
                                                  self.waivers, 'av80.esnet_shell')
                self.assertTrue(active)
                self.assertFalse(waived)

    def test_timing_failures_and_other_coverage_remain_visible(self):
        remaining = [v.finding('timing', 'pulse_width', 'Worst slack -0.1 ns'),
                     v.finding('constraints', 'no_clock', PINS[0]),
                     v.finding('cdc', 'CDC-10', PINS[0])]
        active, waived, _ = v.apply_waivers(v.coverage_findings(coverage()) + remaining,
                                          self.waivers, 'av80.esnet_shell')
        self.assertEqual(active, remaining)
        self.assertEqual(sum(f['count'] for f in waived), 4)


if __name__ == '__main__':
    unittest.main()
