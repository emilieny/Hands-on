#!/usr/bin/env python3
"""Generate independent AES-128 reference vectors for the Week 6 testbench."""

from __future__ import annotations

from pathlib import Path
import sys


def gf_multiply(left: int, right: int) -> int:
    result = 0
    while right:
        if right & 1:
            result ^= left
        left = ((left << 1) ^ (0x11B if left & 0x80 else 0)) & 0xFF
        right >>= 1
    return result


def rotate_byte(value: int, amount: int) -> int:
    return ((value << amount) | (value >> (8 - amount))) & 0xFF


def make_sbox() -> tuple[int, ...]:
    values = []
    for value in range(256):
        inverse = 0 if value == 0 else next(
            candidate
            for candidate in range(1, 256)
            if gf_multiply(value, candidate) == 1
        )
        values.append(
            inverse
            ^ rotate_byte(inverse, 1)
            ^ rotate_byte(inverse, 2)
            ^ rotate_byte(inverse, 3)
            ^ rotate_byte(inverse, 4)
            ^ 0x63
        )
    return tuple(values)


SBOX = make_sbox()


def expand_key(key: bytes) -> tuple[bytes, ...]:
    if len(key) != 16:
        raise ValueError("AES-128 keys must be 16 bytes")

    words = [list(key[index : index + 4]) for index in range(0, 16, 4)]
    round_constant = 1
    for word_index in range(4, 44):
        temporary = words[word_index - 1][:]
        if word_index % 4 == 0:
            temporary = temporary[1:] + temporary[:1]
            temporary = [SBOX[value] for value in temporary]
            temporary[0] ^= round_constant
            round_constant = gf_multiply(round_constant, 2)
        words.append(
            [words[word_index - 4][i] ^ temporary[i] for i in range(4)]
        )

    return tuple(
        bytes(value for word in words[start : start + 4] for value in word)
        for start in range(0, 44, 4)
    )


def add_round_key(state: list[int], round_key: bytes) -> list[int]:
    return [value ^ round_key[index] for index, value in enumerate(state)]


def sub_bytes(state: list[int]) -> list[int]:
    return [SBOX[value] for value in state]


def shift_rows(state: list[int]) -> list[int]:
    return [
        state[row + 4 * ((column + row) % 4)]
        for column in range(4)
        for row in range(4)
    ]


def mix_columns(state: list[int]) -> list[int]:
    result = state[:]
    for column in range(4):
        offset = 4 * column
        a0, a1, a2, a3 = state[offset : offset + 4]
        result[offset] = gf_multiply(a0, 2) ^ gf_multiply(a1, 3) ^ a2 ^ a3
        result[offset + 1] = a0 ^ gf_multiply(a1, 2) ^ gf_multiply(a2, 3) ^ a3
        result[offset + 2] = a0 ^ a1 ^ gf_multiply(a2, 2) ^ gf_multiply(a3, 3)
        result[offset + 3] = gf_multiply(a0, 3) ^ a1 ^ a2 ^ gf_multiply(a3, 2)
    return result


def encrypt_block(key: bytes, plaintext: bytes) -> bytes:
    if len(plaintext) != 16:
        raise ValueError("AES blocks must be 16 bytes")

    round_keys = expand_key(key)
    state = add_round_key(list(plaintext), round_keys[0])
    for round_index in range(1, 10):
        state = mix_columns(shift_rows(sub_bytes(state)))
        state = add_round_key(state, round_keys[round_index])
    state = shift_rows(sub_bytes(state))
    state = add_round_key(state, round_keys[10])
    return bytes(state)


def xor_blocks(left: bytes, right: bytes) -> bytes:
    return bytes(a ^ b for a, b in zip(left, right))


def plaintext_block(mode: str, index: int) -> bytes:
    if mode == "cbc" and index == 0:
        return bytes.fromhex("6bc1bee22e409f96e93d7e117393172a")
    if mode == "cbc" and index == 1:
        return bytes.fromhex("ae2d8a571e03ac9c9eb76fac45af8e51")

    base = bytes.fromhex("00112233445566778899aabbccddeeff")
    return base if index == 0 else xor_blocks(base, bytes(15) + bytes([index]))


def generate_vectors() -> list[str]:
    modes = (
        ("ecb", bytes.fromhex("000102030405060708090a0b0c0d0e0f"), bytes(16)),
        (
            "cbc",
            bytes.fromhex("2b7e151628aed2a6abf7158809cf4f3c"),
            bytes.fromhex("000102030405060708090a0b0c0d0e0f"),
        ),
        (
            "ctr",
            bytes.fromhex("000102030405060708090a0b0c0d0e0f"),
            bytes.fromhex("00112233445566778899aabbccddeeff"),
        ),
    )
    vectors = []

    for mode, key, iv in modes:
        chain = iv
        for block_index in range(256):
            plaintext = plaintext_block(mode, block_index)
            if mode == "ecb":
                ciphertext = encrypt_block(key, plaintext)
            elif mode == "cbc":
                ciphertext = encrypt_block(key, xor_blocks(plaintext, chain))
                chain = ciphertext
            else:
                counter = block_index.to_bytes(8, "big")
                counter_block = xor_blocks(iv, bytes(8) + counter)
                ciphertext = xor_blocks(plaintext, encrypt_block(key, counter_block))
            vectors.append((plaintext + ciphertext).hex())

    return vectors


def main() -> None:
    known_key = bytes.fromhex("000102030405060708090a0b0c0d0e0f")
    known_plaintext = bytes.fromhex("00112233445566778899aabbccddeeff")
    known_ciphertext = bytes.fromhex("69c4e0d86a7b0430d8cdb78070b4c55a")
    if encrypt_block(known_key, known_plaintext) != known_ciphertext:
        raise RuntimeError("AES-128 FIPS-197 self-test failed")

    vectors = generate_vectors()
    if vectors[256][32:] != "7649abac8119b246cee98e9b12e9197d":
        raise RuntimeError("AES-CBC NIST first-block self-test failed")
    if vectors[257][32:] != "5086cb9b507219ee95db113a917678b2":
        raise RuntimeError("AES-CBC NIST second-block self-test failed")
    if vectors[512][32:] != "69d5c2eb2e2e624750541d3bbc692ba5":
        raise RuntimeError("AES-CTR first-block self-test failed")

    output_path = (
        Path(sys.argv[1])
        if len(sys.argv) > 1
        else Path(__file__).with_name("semana06_vectors.hex")
    )
    output_path.write_text("\n".join(vectors) + "\n", encoding="ascii")
    print(f"Generated {len(vectors)} AES reference vectors: {output_path}")


if __name__ == "__main__":
    main()
