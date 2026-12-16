import argparse
from pathlib import Path
import shlex
from shutil import copyfile
import sys
from tempfile import TemporaryDirectory

from cocotb_tools.runner import get_results, get_runner


TESTS = Path(__file__).resolve().parent
REPO = TESTS.parent
ACCELERATOR = REPO / "Convolution FPGA" / "Accelerator"
ACCELERATOR_TESTS = TESTS / "accelerator"
PROCESSOR_PROJECT = REPO / "RISC_V Processor On FPGA"

CASES = {
    "mac": ("quantized_mac", "test_quantized_mac", [ACCELERATOR / "quantized_mac.sv"]),
    "mmio": (
        "accelerator_mmio",
        "test_accelerator_mmio",
        [ACCELERATOR / "quantized_mac.sv", ACCELERATOR / "accelerator_mmio.sv"],
    ),
    "cpu": ("accelerator_cpu_tb", "test_accelerator_cpu", [ACCELERATOR_TESTS / "accelerator_cpu_tb.sv"]),
}


def processor_sources():
    assignment = ["set_global_assignment", "-name", "SYSTEMVERILOG_FILE"]
    sources = []
    for line in (PROCESSOR_PROJECT / "Minilab0.qsf").read_text().splitlines():
        fields = shlex.split(line, comments=True)
        if fields[:3] == assignment:
            sources.append((PROCESSOR_PROJECT / fields[3]).resolve())
    if not sources:
        raise SystemExit("No SystemVerilog sources found in Minilab0.qsf")
    return sources


def run_suite(simulator, cases, output):
    for name in cases:
        top, test_module, sources = CASES[name]
        if name == "cpu":
            sources = processor_sources() + sources
        build = output / simulator / name
        runner = get_runner(simulator)
        runner.build(
            sources=sources,
            hdl_toplevel=top,
            build_dir=build,
            timescale=("1ns", "1ps"),
            always=True,
        )
        if name == "cpu":
            copyfile(ACCELERATOR_TESTS / "accelerator_cpu.hex", build / "accelerator_cpu.hex")
        results = runner.test(
            hdl_toplevel=top,
            test_module=test_module,
            build_dir=build,
            test_dir=build,
            results_xml="results.xml",
            extra_env={"PYTHONDONTWRITEBYTECODE": "1"},
        )
        total, failed = get_results(results)
        if total == 0 or failed:
            raise SystemExit(f"{name}: {failed} failed out of {total} tests")


def main():
    parser = argparse.ArgumentParser(description="Run the accelerator cocotb tests.")
    parser.add_argument("--sim", choices=("icarus", "verilator"), default="icarus")
    parser.add_argument("--case", choices=CASES, action="append", help="Run only this case; repeat to select more than one")
    parser.add_argument("--build-dir", type=Path, help="Keep simulator builds and XML results in this directory")
    args = parser.parse_args()
    sys.path.insert(0, str(ACCELERATOR_TESTS))
    cases = args.case or CASES
    if args.build_dir is not None:
        run_suite(args.sim, cases, args.build_dir.resolve())
    else:
        with TemporaryDirectory(prefix="face-filter-cocotb-") as directory:
            run_suite(args.sim, cases, Path(directory))


if __name__ == "__main__":
    main()
