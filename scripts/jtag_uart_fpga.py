#!/usr/bin/env python3
"""Python client for the JTAG UART demo.

Same commands as jtag_fpga.py from the vJTAG demo:

    write <address> <value>          write a 16-bit value
    read <address> <expected>        read and compare: MATCH / MISMATCH
    verbose <quiet|normal|debug>     change the amount of messages
    history                          show the command history
    exit                             quit

With --script FILE the client runs the commands of a test file instead of
the console and prints a summary (see scripts/hw_tests.txt). Test files
also accept:

    raw <expected> <line>            send a line as it is, check the response
    prompt <text>                    ask the user to do something, wait for Enter
    check <question>                 ask the user a yes/no question

Instead of a Tcl server, the client starts juart-terminal as a subprocess
and exchanges text lines with the FPGA through its standard input and
output:

    write 0x4 0xCAFE  ->  "W 00000004 CAFE"  ->  "OK"
    read 0x8 0x154    ->  "R 00000008"       ->  "0154"

The client always sends the full width (8 address digits, 4 data digits),
as jtag_fpga.py always sent 32 and 16 bits.
"""

import argparse
import atexit
import logging
import os
import queue
import re
import shutil
import subprocess
import sys
import threading
import time

try:
    import readline  # pyreadline3 on Windows (see requirements.txt)
except ImportError:
    readline = None

try:
    import pty  # Linux / macOS only
except ImportError:
    pty = None

DATA_WIDTH = 16
ADDR_WIDTH = 32
MAX_VAL = (1 << DATA_WIDTH) - 1
MAX_ADDR = (1 << ADDR_WIDTH) - 1
HEX_PADDING = DATA_WIDTH // 4

SW_ADDRESS = 0x8  # read at start-up to check the link
HISTORY_FILE = os.path.expanduser("~/.jtag_uart_fpga_history")

# Lines that the FPGA can send: OK, ERR or 4 hex digits.
RESPONSE_RE = re.compile(r"^(OK|ERR|[0-9A-F]{4})$")


# ---------------------------------------------------------------------------
# Command history (same as jtag_fpga.py)
# ---------------------------------------------------------------------------
def load_history():
    if readline is not None and hasattr(readline, "read_history_file"):
        try:
            readline.read_history_file(HISTORY_FILE)
        except Exception:
            pass


def save_history():
    if readline is not None and hasattr(readline, "write_history_file"):
        try:
            readline.write_history_file(HISTORY_FILE)
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Link to the FPGA through juart-terminal
# ---------------------------------------------------------------------------
def find_juart_terminal(path=None):
    """juart-terminal from --juart, from PATH or next to quartus_sh."""
    if path:
        return path
    found = shutil.which("juart-terminal")
    if found:
        return found
    quartus_sh = shutil.which("quartus_sh")
    if quartus_sh:
        bin_dir = os.path.dirname(os.path.realpath(quartus_sh))
        for candidate in (
            os.path.join(bin_dir, "juart-terminal"),
            os.path.join(bin_dir, "..", "linux64", "juart-terminal"),
            os.path.join(bin_dir, "juart-terminal.exe"),
        ):
            if os.path.isfile(candidate):
                return os.path.normpath(candidate)
    return None


class JuartLink:
    """Runs juart-terminal and exchanges command lines with the FPGA.

    On Linux the output of juart-terminal goes through a pseudo-terminal,
    so it is not held in a buffer. Its own messages (connection status)
    are ignored: only lines that look like a response are returned.
    """

    def __init__(self, juart, cable, device, instance, use_pty=True):
        cmd = [juart, "-c", str(cable), "-d", str(device), "-i", str(instance)]
        logging.debug(f"Starting: {' '.join(cmd)}")

        self._lines = queue.Queue()
        use_pty = use_pty and pty is not None

        if use_pty:
            master_fd, slave_fd = pty.openpty()
            self.proc = subprocess.Popen(
                cmd, stdin=subprocess.PIPE, stdout=slave_fd,
                stderr=subprocess.STDOUT, bufsize=0,
            )
            os.close(slave_fd)
            self._out_fd = master_fd
        else:
            self.proc = subprocess.Popen(
                cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, bufsize=0,
            )
            self._out_fd = self.proc.stdout.fileno()

        self._reader = threading.Thread(target=self._read_output, daemon=True)
        self._reader.start()

    def _read_output(self):
        """Splits the output of juart-terminal into lines."""
        partial = bytearray()
        while True:
            try:
                chunk = os.read(self._out_fd, 1024)
            except OSError:  # the pseudo-terminal closes when the process ends
                break
            if not chunk:
                break
            partial += chunk
            while b"\n" in partial:
                line, _, rest = partial.partition(b"\n")
                partial = bytearray(rest)
                self._lines.put(line.decode("ascii", errors="replace").strip())
        self._lines.put(None)  # end of output

    def read_response(self, timeout):
        """Next response line from the FPGA (OK, ERR or 4 hex digits)."""
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError(f"no response after {timeout} s")
            try:
                line = self._lines.get(timeout=remaining)
            except queue.Empty:
                raise TimeoutError(f"no response after {timeout} s") from None
            if line is None:
                raise ConnectionError("juart-terminal has exited")
            if RESPONSE_RE.match(line):
                logging.debug(f"FPGA -> '{line}'")
                return line
            if line:
                logging.debug(f"juart-terminal: {line}")

    def transact(self, command, timeout):
        """Sends one command line and returns the response line."""
        if self.proc.poll() is not None:
            raise ConnectionError("juart-terminal has exited")
        logging.debug(f"FPGA <- '{command}'")
        self.proc.stdin.write((command + "\n").encode("ascii"))
        self.proc.stdin.flush()
        return self.read_response(timeout)

    def close(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        logging.info("juart-terminal closed.")


# ---------------------------------------------------------------------------
# FPGA operations
# ---------------------------------------------------------------------------
def write_value_to_fpga(link, address, value, timeout):
    response = link.transact(f"W {address:08X} {value:04X}", timeout)
    if response != "OK":
        logging.error(f"Write failed: the FPGA answered '{response}'.")
        return False
    return True


def read_value_from_fpga(link, address, timeout):
    response = link.transact(f"R {address:08X}", timeout)
    if response == "ERR" or response == "OK":
        logging.error(f"Read failed: the FPGA answered '{response}'.")
        return None
    logging.info(f"Python received {DATA_WIDTH}-bit hex response: '{response}'")
    return int(response, 16)


def open_link(args):
    juart = find_juart_terminal(args.juart)
    if juart is None:
        logging.error("juart-terminal not found. Add it to PATH or use --juart.")
        return None
    link = JuartLink(juart, args.cable, args.device, args.instance, use_pty=not args.no_pty)

    # The first read also waits for juart-terminal to connect.
    try:
        sw = read_value_from_fpga(link, SW_ADDRESS, args.startup_timeout)
    except (TimeoutError, ConnectionError) as e:
        logging.error(f"No response from the FPGA: {e}.")
        logging.error("Check that the board is programmed (MODE=cmd) and the "
                      "cable/device numbers (jtagconfig).")
        link.close()
        return None
    if sw is None:
        link.close()
        return None
    logging.info(f"Connected to the FPGA through {juart} (SW = 0x{sw:0{HEX_PADDING}X}).")
    return link


# ---------------------------------------------------------------------------
# Interactive console (same commands as jtag_fpga.py)
# ---------------------------------------------------------------------------
def parse_integer_argument(arg_str, arg_name="argument"):
    try:
        return int(arg_str, 0)
    except ValueError:
        logging.error(f"Invalid format for {arg_name}: '{arg_str}'. Must be an integer.")
        return None


def set_verbosity(level_str):
    logger = logging.getLogger()
    if level_str == "quiet":
        logger.setLevel(logging.ERROR)
        logging.error("Verbosity set to QUIET.")
    elif level_str == "normal":
        logger.setLevel(logging.INFO)
        logging.info("Verbosity set to NORMAL.")
    elif level_str == "debug":
        logger.setLevel(logging.DEBUG)
        logging.debug("Verbosity set to DEBUG.")
    else:
        logging.error("Unknown verbosity level. Use 'quiet', 'normal', or 'debug'.")


def run_write(link, parts, timeout):
    """Returns True if the FPGA acknowledged the write."""
    if len(parts) != 3:
        logging.error("Usage: write <address> <value>")
        return False
    address = parse_integer_argument(parts[1], "address")
    value = parse_integer_argument(parts[2], "value")
    if address is None or value is None:
        return False
    if not 0 <= address <= MAX_ADDR:
        logging.error(f"Address 0x{address:X} out of {ADDR_WIDTH}-bit range.")
        return False
    if not 0 <= value <= MAX_VAL:
        logging.error(f"Value to write ({value}) out of {DATA_WIDTH}-bit range (0-{MAX_VAL}).")
        return False
    logging.info(f"Executing WRITE: Address=0x{address:X}, Value={value} (0x{value:0{HEX_PADDING}x})")
    if write_value_to_fpga(link, address, value, timeout):
        logging.info("Write acknowledged (OK).")
        return True
    return False


def run_read(link, parts, timeout):
    """Returns True on MATCH."""
    if len(parts) != 3:
        logging.error("Usage: read <address> <expected_value>")
        return False
    address = parse_integer_argument(parts[1], "address")
    expected = parse_integer_argument(parts[2], "expected_value")
    if address is None or expected is None:
        return False
    if not 0 <= address <= MAX_ADDR:
        logging.error(f"Address 0x{address:X} out of {ADDR_WIDTH}-bit range.")
        return False
    if not 0 <= expected <= MAX_VAL:
        logging.error(f"Expected value ({expected}) out of {DATA_WIDTH}-bit range (0-{MAX_VAL}).")
        return False
    logging.info(f"Executing READ: Address=0x{address:X}, Expecting=0x{expected:0{HEX_PADDING}x}")
    actual = read_value_from_fpga(link, address, timeout)
    if actual is None:
        logging.error("Failed to get actual value from FPGA.")
        return False
    logging.info(f"Value actually read from FPGA: {actual} (0x{actual:0{HEX_PADDING}x})")
    if actual == expected:
        logging.info("MATCH: Read value matches expected value.")
        return True
    logging.warning(
        f"MISMATCH: Expected 0x{expected:0{HEX_PADDING}x}, Got 0x{actual:0{HEX_PADDING}x}."
    )
    return False


def show_history():
    if readline is not None and hasattr(readline, "get_current_history_length"):
        logging.info("Command History:")
        for i in range(1, readline.get_current_history_length() + 1):
            item = readline.get_history_item(i)
            if item:
                logging.info(f"  {i}: {item}")
    else:
        logging.info("Readline history not available.")


def main_loop(link, timeout):
    print(f"\nJTAG UART Command Processor ({DATA_WIDTH}-bit)")
    print("Available commands: write <address> <value>, read <address> <expected>, "
          "verbose <quiet|normal|debug>, history, exit")
    print(f"Values should be 0-{MAX_VAL}. Use Up/Down arrows for command history.\n")

    try:
        while True:
            try:
                user_input = input("JTAG-UART> ").strip()
            except EOFError:
                break
            parts = user_input.split()
            if not parts:
                continue
            command = parts[0].lower()

            try:
                if command == "exit":
                    break
                elif command == "verbose":
                    if len(parts) == 2:
                        set_verbosity(parts[1].lower())
                    else:
                        level = logging.getLevelName(logging.getLogger().getEffectiveLevel())
                        logging.info(f"Current verbosity: {level}. "
                                     "Usage: verbose <quiet|normal|debug>")
                elif command == "write":
                    run_write(link, parts, timeout)
                elif command == "read":
                    run_read(link, parts, timeout)
                elif command == "history":
                    show_history()
                else:
                    logging.error(f"Unknown command: '{command}'. Type 'exit' to quit.")
            except TimeoutError as e:
                logging.error(f"Timeout waiting for the FPGA: {e}.")
            except ConnectionError as e:
                logging.error(f"Connection lost: {e}.")
                break
    except KeyboardInterrupt:
        print()


# ---------------------------------------------------------------------------
# Test files (--script)
# ---------------------------------------------------------------------------
def run_raw(link, parts, timeout):
    """raw <expected> <line>: sends the line as it is. True if the response matches."""
    if len(parts) < 3:
        logging.error("Usage: raw <expected_response> <line to send>")
        return False
    expected = parts[1].upper()
    line = " ".join(parts[2:])
    logging.info(f"Sending raw line '{line}', expecting '{expected}'")
    response = link.transact(line, timeout)
    if response == expected:
        logging.info(f"MATCH: the FPGA answered '{response}'.")
        return True
    logging.warning(f"MISMATCH: Expected '{expected}', Got '{response}'.")
    return False


def ask(text):
    """Reads one answer from the user (the test file is not stdin)."""
    try:
        return input(text)
    except EOFError:
        return ""


def run_script(link, path, timeout):
    """Runs a test file. Returns 0 if every check passed, 1 otherwise."""
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.readlines()
    except OSError as e:
        logging.error(f"Cannot open test file: {e}")
        return 1

    print(f"\nRunning hardware tests from {path}\n")
    passed = 0
    failures = []

    for number, raw_line in enumerate(lines, start=1):
        text = raw_line.split("#", 1)[0].strip()
        if not text:
            continue
        parts = text.split()
        command = parts[0].lower()
        print(f"[line {number}] {text}")

        try:
            if command == "prompt":
                ask(f"  >>> {' '.join(parts[1:])}  [Enter to continue] ")
                continue
            if command == "check":
                answer = ask(f"  ??? {' '.join(parts[1:])}  [y/n] ")
                ok = answer.strip().lower() in ("y", "yes", "s", "si")
                if not ok:
                    logging.warning("User answered no.")
            elif command == "write":
                ok = run_write(link, parts, timeout)
            elif command == "read":
                ok = run_read(link, parts, timeout)
            elif command == "raw":
                ok = run_raw(link, parts, timeout)
            else:
                logging.error(f"Unknown command in test file: '{command}'.")
                ok = False
        except TimeoutError as e:
            logging.error(f"Timeout waiting for the FPGA: {e}.")
            ok = False
        except ConnectionError as e:
            logging.error(f"Connection lost: {e}.")
            failures.append((number, text))
            break

        if ok:
            passed += 1
        else:
            failures.append((number, text))

    total = passed + len(failures)
    print("\n" + "=" * 60)
    print(f"Hardware test summary: {total} checks, {passed} passed, {len(failures)} failed")
    for number, text in failures:
        print(f"  FAIL  line {number}: {text}")
    print("=" * 60)
    return 0 if not failures else 1


# ---------------------------------------------------------------------------
# Command line
# ---------------------------------------------------------------------------
def build_parser():
    parser = argparse.ArgumentParser(
        description="Client for the JTAG UART demo (uses juart-terminal)."
    )
    parser.add_argument("-c", "--cable", default="1",
                        help="JTAG cable number (default: 1).")
    parser.add_argument("-d", "--device", type=int, default=2,
                        help="FPGA position in the JTAG chain (default: 2, "
                             "after the HPS on the DE10-Standard).")
    parser.add_argument("-i", "--instance", type=int, default=0,
                        help="JTAG UART instance (default: 0).")
    parser.add_argument("--juart", default=None,
                        help="Path to juart-terminal (default: PATH or next to quartus_sh).")
    parser.add_argument("--timeout", type=float, default=2.0,
                        help="Seconds to wait for each response (default: 2).")
    parser.add_argument("--startup-timeout", type=float, default=10.0,
                        help="Seconds to wait for the first response (default: 10).")
    parser.add_argument("--script", default=None, metavar="FILE",
                        help="Run the commands of a test file and print a summary.")
    parser.add_argument("--no-pty", action="store_true",
                        help="Read juart-terminal through a plain pipe (Linux only).")
    parser.add_argument("-q", "--quiet", action="store_const", const=logging.ERROR,
                        dest="verbosity", help="Set verbosity to quiet (only errors).")
    parser.add_argument("-v", "--verbose", action="store_const", const=logging.DEBUG,
                        dest="verbosity", help="Set verbosity to debug (all messages).")
    parser.set_defaults(verbosity=logging.INFO)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    logging.basicConfig(level=args.verbosity, format="|%(levelname)s| %(message)s")

    if readline is not None:
        load_history()
        atexit.register(save_history)
    elif os.name == "nt":
        logging.info("For command history on Windows, install 'pyreadline3' "
                     "(pip install -r requirements.txt).")

    link = open_link(args)
    if link is None:
        return 1
    try:
        if args.script:
            return run_script(link, args.script, args.timeout)
        main_loop(link, args.timeout)
    finally:
        link.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
