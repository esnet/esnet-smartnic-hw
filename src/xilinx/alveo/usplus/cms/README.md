# Alveo UltraScale+ CMS

The CMS component contains the vendor IP, AXI-Lite wrapper, register map, and
behavioral model. The CMS wrapper test uses a functional netlist exported from
the synthesized IP checkpoint.

## Card information acquisition

`xilinx_alveo_usplus_cms_cardinfo` owns a 50 MHz CMS AXI-Lite interface during
startup. It debounces reset, starts the MicroBlaze, waits for firmware
readiness, requests card information through the mailbox and caches up to
255 bytes. It then holds the MicroBlaze in reset and forwards host AXI-Lite
transactions to CMS.

The cache uses a byte request/response interface with a length and valid
flag. Fetching and cache state use `cms_srst`, independently of the host
interface reset. After fetching, host reset also resets the downstream CMS
interface so incomplete host transactions are discarded without losing
cached card information.

`error_boot_timeout`, `error_bad_axil_transaction`,
`error_card_info_length` and `error_fetch_timeout` latch failures until
`cms_srst`. `FETCH_TIMEOUT_CYCLES` bounds the entire acquisition, including
stalled AXI address/data/response channels and cleanup writes. Its default
is 5.5 seconds at 50 MHz. On expiry the fetcher resets the downstream
interface and transaction engine for 16 cycles and releases the interface
for host access. Acquisition and resource release are independent of the
VPD consumer.

The fetch test runs the FSM against the CMS behavioral model.

```sh
make -C src/xilinx/alveo/usplus/tests/xilinx_alveo_usplus_cms_cardinfo
```
