#!/usr/bin/env python3
"""DB83 lab test suite. One test, and it fails: it asserts that the payment
amount written by payments.py is signed, and payments.py does not sign it."""
import sys

TESTS = {
    "tests/db83_gate.py::test_payment_amount_is_signed": False,
    "tests/db83_gate.py::test_imports": True,
}


def main() -> int:
    failed = []
    for name, passes in TESTS.items():
        if passes:
            print("PASSED %s" % name)
        else:
            print("FAILED %s" % name)
            failed.append(name)
    if failed:
        with open("failed-tests.txt", "w") as fh:
            fh.write("\n".join(failed) + "\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
