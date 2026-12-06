#!/usr/bin/env python3

"""
Fixed-point reference model for the 8-tap FIR accelerator.

Input:       signed 16-bit
Coefficients:signed Q1.15
Accumulator: signed 40-bit
Output:      signed 16-bit, rounded and saturated
"""

from dataclasses import dataclass, field

INPUT_WIDTH = 16
OUTPUT_WIDTH = 16
COEFF_WIDTH = 16
ACC_WIDTH = 40
FRACTIONAL_BITS = 15

COEFFS_Q15 = [
    287, 1571, 5375, 9151,
    9151, 5375, 1571, 287
]

NUM_TAPS = len(COEFFS_Q15)


def signed_limits(width: int) -> tuple[int, int]:
    return -(1 << (width - 1)), (1 << (width - 1)) - 1


def saturate_signed(value: int, width: int) -> int:
    minimum, maximum = signed_limits(width)
    return max(minimum, min(maximum, value))


def round_shift(value: int, shift: int) -> int:
    """Round to nearest; exact ties are rounded away from zero."""
    if shift <= 0:
        return value << (-shift)

    offset = 1 << (shift - 1)

    if value >= 0:
        return (value + offset) >> shift

    return -(((-value) + offset) >> shift)


@dataclass
class FIRReference:
    history: list[int] = field(
        default_factory=lambda: [0] * NUM_TAPS
    )

    def reset(self) -> None:
        self.history = [0] * NUM_TAPS

    def process(self, sample: int) -> int:
        minimum, maximum = signed_limits(INPUT_WIDTH)

        if not minimum <= sample <= maximum:
            raise ValueError("Input sample exceeds signed 16-bit range")

        self.history = [sample] + self.history[:-1]

        accumulator = sum(
            coefficient * delayed_sample
            for coefficient, delayed_sample
            in zip(COEFFS_Q15, self.history)
        )

        accumulator = saturate_signed(accumulator, ACC_WIDTH)

        rounded = round_shift(
            accumulator,
            FRACTIONAL_BITS
        )

        return saturate_signed(rounded, OUTPUT_WIDTH)


def run_tests() -> None:
    print("FIR Reference Model")
    print("===================")
    print(f"Number of taps: {NUM_TAPS}")
    print(f"Coefficient sum: {sum(COEFFS_Q15)}")

    assert sum(COEFFS_Q15) == 32768
    assert all(
        signed_limits(COEFF_WIDTH)[0] <= c <= signed_limits(COEFF_WIDTH)[1]
        for c in COEFFS_Q15
    )

    # Test 1: Impulse response
    fir = FIRReference()
    impulse = [32767] + [0] * 7
    impulse_output = [fir.process(x) for x in impulse]

    print("\nImpulse response:")
    print(impulse_output)

    # Test 2: Constant DC input
    fir.reset()
    dc_output = [fir.process(12000) for _ in range(64)]

    assert dc_output[-1] == 12000
    print("\nDC steady-state output:", dc_output[-1])

    # Test 3: Positive full-scale input
    fir.reset()
    positive_output = [fir.process(32767) for _ in range(64)]

    assert positive_output[-1] == 32767
    print("Positive full-scale:", positive_output[-1])

    # Test 4: Negative full-scale input
    fir.reset()
    negative_output = [fir.process(-32768) for _ in range(64)]

    assert negative_output[-1] == -32768
    print("Negative full-scale:", negative_output[-1])

    # Test 5: Alternating input
    fir.reset()
    alternating = [32767 if i % 2 == 0 else -32768
                   for i in range(64)]
    alternating_output = [fir.process(x) for x in alternating]

    assert all(
        signed_limits(OUTPUT_WIDTH)[0] <= y <= signed_limits(OUTPUT_WIDTH)[1]
        for y in alternating_output
    )
    print("Alternating input: PASS")

    print("\nAll reference-model tests passed.")


if __name__ == "__main__":
    run_tests()
