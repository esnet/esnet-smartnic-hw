from robot.api.deco import keyword, library

from robot.libraries.BuiltIn import BuiltIn

from importlib.util import find_spec
from pathlib import Path

import os
import subprocess
import time
import sys
import json

sys.path.insert(0, os.environ['XILINX_VIVADO'] + '/tps/lib/python3.8')

from p4_robot import API as P4RobotAPI
from p4bm_metadata import parse_metadata_file, write_metadata_file

import bmpy_utils as utils

from bm_runtime.standard import Standard
from bm_runtime.standard.ttypes import *
from runtime_CLI import load_json_config, parse_match_key, parse_param

import runtime_CLI

from scapy.data import DLT_EN10MB
from scapy.utils import RawPcapWriter

XSA_RUNTIME = find_spec("xsa_CLI") is not None
if XSA_RUNTIME:
    from xsa_CLI import XsaVnp4API, load_json_xsa
else:
    from bm_vitisnetp4_cli import BmVitisNetP4API

#---------------------------------------------------------------------------------------------------
@library
class Library(P4RobotAPI):
    def __init__(self, *args, **kwargs):
        self.cmd_log = []

    @keyword
    def p4_start_server(self, p4_json_path, externs=None, **kwargs):
        # Look up the user-provided output directory
        robot_built_in = BuiltIn()
        output_dir = robot_built_in.get_variable_value('${OUTPUT DIR}')

        # Generate any target-specific options
        target_options = []
        if externs is not None and len(externs) > 0:
            # Generate a comma separated list of loadable modules to simulate externs
            target_options.append("--load-modules")
            target_options.append(",".join(externs))

        stdout = open(output_dir + '/p4bm-vitisnet.err.txt', 'w')
        self.s = subprocess.Popen(["p4bm-vitisnet",
                                   "--thrift-port", "9090",
                                   "--log-file", output_dir + '/p4bm-vitisnet.log',
                                   "--log-flush",
                                   p4_json_path]
                                  +
                                  ["--"]
                                  +
                                  target_options,
                                  stdout=stdout,
                                  stderr=subprocess.STDOUT)

        # Give the sim some time to start up to prevent stderr noise when trying to connect below
        time.sleep(0.5)

        if self.s.poll() is not None:
            # Failed to start the p4bm process
            raise Exception("Failed to start p4bm simulator.  See p4bm-vitisnet.err.log for details.")

        try:
            api = XsaVnp4API if XSA_RUNTIME else BmVitisNetP4API
            pre_type = runtime_CLI.PreType.none if XSA_RUNTIME else None
            services = runtime_CLI.RuntimeAPI.get_thrift_services(pre_type)
            services.extend(api.get_thrift_services())

            if XSA_RUNTIME:
                self.standard, self.mc, self.vitisnetp4 = runtime_CLI.thrift_connect(
                    '127.0.0.1', 9090, services
                )
                runtime_CLI.load_json_config(self.standard, None, load_json_xsa)
            else:
                self.standard, self.mc, self.vitisnetp4 = runtime_CLI.thrift_connect(
                    '127.0.0.1', 9090, 2, services
                )
                runtime_CLI.load_json_config(self.standard, None)
            self.cli = api(pre_type, self.standard, self.mc, self.vitisnetp4)
        except:
            raise Exception("Failed to connect to p4bm simulator.  See p4bm-vitisnet.err.log for details.")

    @keyword
    def p4_stop_server(self):
        self.vitisnetp4.exit()

    @keyword
    def p4_get_config(self):
       config = self.standard.bm_get_config()
       print(config)

    @keyword
    def p4_reset_cmd_log(self):
        self.cmd_log = []

    @keyword
    def p4_write_cmd_log(self, cmd_log_filename):
        with open(cmd_log_filename, 'w') as f:
            for l in self.cmd_log:
                f.write(l)
                f.write('\n')

    @keyword
    def p4_apply_cmd_log(self, cmd_log_filename):
        with open(cmd_log_filename, 'r') as f:
            for l in f.readlines():
                self.p4_cmd(l)

    @keyword
    def p4_read_metadata(self, metadata_filename):
        return(parse_metadata_file(metadata_filename))

    @keyword
    def p4_write_metadata(self, recs, metadata_filename):
        write_metadata_file(recs, metadata_filename)

    # Execute a command via the high level p4bm CLI language and show the result
    @keyword
    def p4_cmd(self, line):
        print(self.cli.onecmd(line))
        self.cmd_log.append(line)

    @keyword
    def p4_reset_state(self):
        self.standard.bm_reset_state()
        self.cmd_log = []

    @keyword
    def p4_run_traffic(self, pcap_path):
        self.vitisnetp4.run_traffic([pcap_path])
        if XSA_RUNTIME:
            # XSA can leave a zero-packet capture without its global header
            # until shutdown. Make it readable after the run_traffic RPC.
            capture = Path(f"{pcap_path}_out.pcap")
            with capture.open("r+b") as stream:
                if not stream.read(1):
                    RawPcapWriter(stream, linktype=DLT_EN10MB).write_header(None)

    @keyword
    def p4_read_counter(self, counter_name, index):
        ctr = self.standard.bm_counter_read(None, counter_name, int(index))
        return(ctr)

    @keyword
    def p4_counter_reset_one(self, counter_name):
        self.standard.bm_counter_reset_all(None, counter_name)

    @keyword
    def p4_counter_reset_all(self):
        config = json.loads(self.standard.bm_get_config())
        for counter in config['counter_arrays']:
            self.standard.bm_counter_reset_all(None, counter['name'])

    @keyword
    def p4_register_read(self, register_name, index):
        reg = self.standard.bm_register_read(None, register_name, int(index))
        return(int.from_bytes(reg, byteorder='big'))

    @keyword
    def p4_register_read_all(self, register_name):
        regs = self.standard.bm_register_read_all(None, register_name)
        regints = map(lambda x: int.from_bytes(x, byteorder='big'), regs)
        return(regs)

    @keyword
    def p4_register_write(self, register_name, index, value):
        self.standard.bm_register_write(None, register_name, int(index), int(value))

    @keyword
    def p4_register_write_range(self, register_name, start_index, end_index, value):
        self.standard.bm_register_write_range(None, register_name, int(start_index), int(end_index), int(value))

    @keyword
    def p4_register_reset(self, register_name):
        self.standard.bm_register_reset(None, register_name)

    @keyword
    def p4_register_reset_all(self):
        config = json.loads(self.standard.bm_get_config())
        for register in config['register_arrays']:
            self.standard.bm_register_reset(None, register['name'])


