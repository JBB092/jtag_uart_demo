# scripts

| File                | Contents                                                   |
|---------------------|------------------------------------------------------------|
| `jtag_uart_fpga.py` | Python client (console and test files)                     |
| `hw_tests.txt`      | Hardware tests for `make hw_test`                          |
| `qsys_generate.sh`  | Creates and generates the Platform Designer system (Linux) |
| `qsys_generate.ps1` | Same, for Windows                                          |

## Python client

```sh
make venv                    # once
make client                  # console
make hw_test                 # test file
```

On Windows: `.\run.ps1 venv`, `.\run.ps1 client`, `.\run.ps1 hw_test`.

`make venv` creates `.venv` with `requirements.txt`. On Linux the client
only needs the standard library, so pip prints
`Ignoring pyreadline3: markers 'sys_platform == "win32"' don't match your environment`
and installs nothing: this is expected. On Windows it installs
`pyreadline3` for the command history.

The client is based on `jtag_fpga.py` from the vJTAG demo and keeps its
commands and messages. The difference is the link to the FPGA:

| vJTAG demo                            | This demo                                |
|---------------------------------------|------------------------------------------|
| TCP socket to `jtag_server.tcl`       | `juart-terminal` started as a subprocess |
| `WRITE <32 bits> <16 bits>` in binary | `W 00000004 CAFE` in hex                 |
| No answer to writes                   | `OK` to every write                      |
| `-dw` selects the data width          | 16 bits, fixed by the design             |

How the link works:

- The client runs `juart-terminal -c <cable> -d <device> -i 0` and writes
  command lines to its standard input.
- On Linux the output of `juart-terminal` goes through a pseudo-terminal,
  so it is not held in a buffer. On Windows (and with `--no-pty`) it is a
  plain pipe.
- Only lines that look like a response (`OK`, `ERR` or 4 hex digits) are
  taken as answers; the connection messages of `juart-terminal` are shown
  only with `-v` or `verbose debug`.
- At start-up the client reads the switches (`R 00000008`) to check the
  link, and waits up to 10 s for `juart-terminal` to connect.

| Option              | Default | Use                                    |
|---------------------|---------|----------------------------------------|
| `-c`, `--cable`     | 1       | JTAG cable                             |
| `-d`, `--device`    | 2       | FPGA position in the JTAG chain        |
| `-i`, `--instance`  | 0       | JTAG UART instance                     |
| `--juart`           |         | Path to `juart-terminal`               |
| `--timeout`         | 2       | Seconds to wait for each response      |
| `--startup-timeout` | 10      | Seconds to wait for the first response |
| `--script FILE`     |         | Run a test file instead of the console |
| `--no-pty`          |         | Read `juart-terminal` through a pipe   |
| `-v`, `-q`          |         | Debug or quiet messages                |

## Test files

One command per line; everything after `#` is a comment.

| Command                     | Passes when                                    |
|-----------------------------|------------------------------------------------|
| `write <address> <value>`   | The FPGA answers `OK`                          |
| `read <address> <expected>` | The value read matches                         |
| `raw <expected> <line>`     | The answer to the line, sent as it is, matches |
| `check <question>`          | The user answers `y`                           |
| `prompt <text>`             | (not a check) waits for Enter                  |

The run ends with a summary and the client exits with an error code if any
check failed. `make hw_test HW_TESTS=<file>` runs another file.

## Platform Designer scripts

`qsys_generate.sh` and `qsys_generate.ps1` look for `qsys-script` and
`qsys-generate` on `PATH`, in `$QUARTUS_ROOTDIR/sopc_builder/bin`, or next
to `quartus_sh`. See `quartus/README.md`.
