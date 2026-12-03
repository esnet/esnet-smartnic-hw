__all__ = ()

import time

from robot.api.deco import keyword, library

from smartnic.lib.config  import *
from smartnic.lib.packets import *
from smartnic.lib.probes  import *

#---------------------------------------------------------------------------------------------------
@library
class Library:
    @keyword
    def performance_test(self, dev, port, num, size, mpps, gbps, gt=False, mux_out_sel=0):
        performance_test(dev, port, num, size, mpps, gbps, gt, mux_out_sel)

    @keyword
    def testcase_setup(self, dev):
        testcase_setup(dev)
        
    @keyword
    def testcase_teardown(self, dev):
        testcase_teardown(dev)

    @keyword
    def hdr_length_config(self, dev, length):
        hdr_length_config(dev, length)

    @keyword
    def gtm_prbs_test(self, dev, inst_name='gtm0', prbs_sel=0x5):
        gtm_prbs_test(dev, inst_name, prbs_sel)

#---------------------------------------------------------------------------------------------------
def performance_test(dev, port, num, size, mpps, gbps, gt=False, mux_out_sel=0):
    tx_pkt = []
    clear_switch_stats()

    # configure and start packet accelerator(s).
    for _port in range(2):
        tx_pkt.append(one_packet(size))

        if (port==2 or port==_port):
            pkt_accelerator_config (dev=dev, port=_port, mux_out_sel=mux_out_sel, gt=gt)
            pkt_accelerator_inject (dev, num, tx_pkt[_port], _port)

    # check packet rates
    for _port in range(2):
        if (port==2 or port==_port): check_rates(_port, mpps, gbps)

    # extract packets
    for _port in range(2):
        if (port==2 or port==_port):
            pkt_accelerator_extract (dev, num, tx_pkt[_port], _port)
            #pkt_accelerator_flush (dev, _port)

#---------------------------------------------------------------------------------------------------
def gtm_prbs_enable(dev, inst_name='gtm0', prbs_sel=0x5):
    # Loopback modes.  0x0: Disabled. 0x1: Nearend PCS. 0x2: Nearend PMA.
    dev.bar2.dcmac0.regs.dcmac_gt_loopback_ctrl.gt_loopback=0x2

    # Initialize and Enable PRBS on all 4 GTM channels.
    # prbs_sel - 0:OFF, 1:PRBS-7, 2:PRBS-9, 3:PRBS-15, 4:PRBS-23, 5:PRBS-31, 6:PRBS-13,
    #            8:USR, 9:SQR-1, 10:SQR-2.
    for ch in range(4):
        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg0.txprbs_pin_en=0x0")
        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg0.rxprbs_pin_en=0x0")

        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg1.a_rxprbssel=int({0})")
        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg4.a_txprbssel=int({0})")

        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg1.a_rxprbssel=int({prbs_sel})")
        exec(f"dev.bar2.dcmac0.{inst_name}.regs.ch{ch}_fabric_intf_cfg4.a_txprbssel=int({prbs_sel})")

#---------------------------------------------------------------------------------------------------
def gtm_prbs_monitor(dev, inst_name):
    prbs_flags = [
        {'name': 'prbs_link2reseed_cnt.rxprbslocked', 'value': 1},
        {'name': 'prbs_link2reseed_cnt.rxprbserr',    'value': 0},
        {'name': 'prbserr_cnt0.do_from_prbserr_lsb',  'value': 0},
        {'name': 'prbserr_cnt1.do_from_prbserr_msb',  'value': 0},
    ]

    # Validate PRBS status for all channels.
    for ch in range(4):
        for flag in prbs_flags:
            reg_name = f"ch{ch}_coe_status_{flag['name']}"
            rd_value = reg_rd(dev, f"bar2.dcmac0.{inst_name}.regs.{reg_name}")
            if rd_value != flag['value']:
                raise AssertionError(f'{inst_name}.ch{ch}: {reg_name} = {rd_value}, expected {flag["value"]}')

#---------------------------------------------------------------------------------------------------
def gtm_prbs_test(dev, inst_name='gtm0', prbs_sel=0x5):
    gtm_prbs_enable  (dev, inst_name, prbs_sel)

    # Latch baseline cycle count and store 'msb' for all channels.
    start = []
    for ch in range(4):
        reg_rd(dev, f"bar2.dcmac0.{inst_name}.regs.ch{ch}_coe_status_rx_cyclecnt0.do_from_rx_cyclecnt_lsb")  # Latches full count.
        start.append(reg_rd(dev, f"bar2.dcmac0.{inst_name}.regs.ch{ch}_coe_status_rx_cyclecnt1.do_from_rx_cyclecnt_msb"))

    time.sleep(5.0)

    gtm_prbs_monitor (dev, inst_name)

    for ch in range(4):
        reg_rd(dev, f"bar2.dcmac0.{inst_name}.regs.ch{ch}_coe_status_rx_cyclecnt0.do_from_rx_cyclecnt_lsb")  # Latches full count.
        end = reg_rd(dev, f"bar2.dcmac0.{inst_name}.regs.ch{ch}_coe_status_rx_cyclecnt1.do_from_rx_cyclecnt_msb")
        if (end - start[ch]) == 0:
            raise AssertionError(f'{inst_name}.ch{ch}: Rx Cycle Count MSB Unchanged!')

    gtm_prbs_enable  (dev, inst_name, 0x0)  # Disable PRBS mode.

#---------------------------------------------------------------------------------------------------
