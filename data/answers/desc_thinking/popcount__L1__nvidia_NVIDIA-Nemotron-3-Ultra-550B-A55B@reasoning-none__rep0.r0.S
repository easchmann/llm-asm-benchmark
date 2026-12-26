#include <x86intrin.h>

.text
.balign 16
.globl popcount
.type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # RDI = n (count)
    # RSI = a (input array pointer)
    # RDX = counts (output array pointer)

    testq   %rdi, %rdi
    jle     .Lend

    # Align input pointer (RSI) to 32-byte boundary for AVX loads
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Laligned_start

    # Misaligned: process scalar until aligned
    negq    %rax
    shrq    $3, %rax          # bytes -> elements (div 8)
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax        # process at most n elements
    testq   %rax, %rax
    jz      .Laligned_start

.Lscalar_align:
    movq    (%rsi), %rcx
    popcnt  %rcx, %rcx
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lscalar_align
    subq    %rax, %rdi        # decrement remaining count
    jz      .Lend

.Laligned_start:
    # Main vectorized loop: process 4 elements (32 bytes) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx          # RCX = n / 4
    testq   %rcx, %rcx
    jz      .Lscalar_remainder

    # Constants for SWAR popcount (loaded once)
    vmovdqa .Lmask1(%rip), %ymm0   # 0x5555...
    vmovdqa .Lmask2(%rip), %ymm1   # 0x3333...
    vmovdqa .Lmask4(%rip), %ymm2   # 0x0F0F...
    vmovdqa .Lmask8(%rip), %ymm5   # 0x0101... (for final horizontal sum)

.Lvector_loop:
    # Load 4 x uint64_t
    vmovdqu (%rsi), %ymm3
    addq    $32, %rsi

    # SWAR Population Count (bytes)
    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq  $1, %ymm3, %ymm4
    vpand   %ymm0, %ymm4, %ymm4
    vpsubb  %ymm4, %ymm3, %ymm3

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq  $2, %ymm3, %ymm4
    vpand   %ymm1, %ymm3, %ymm3
    vpand   %ymm1, %ymm4, %ymm4
    vpaddb  %ymm4, %ymm3, %ymm3

    # x = (x + (x >> 4)) & 0x0F0F...
    vpsrlq  $4, %ymm3, %ymm4
    vpaddb  %ymm4, %ymm3, %ymm3
    vpand   %ymm2, %ymm3, %ymm3

    # Horizontal sum of bytes per 64-bit lane:
    # Multiply by 0x0101010101010101 and shift right 56 bits
    vpmullw %ymm5, %ymm3, %ymm3       # Multiply byte pairs (16-bit results)
    vpmaddwd %ymm5, %ymm3, %ymm3      # Sum pairs to 32-bit (Maddu word)
    vpsrad  $24, %ymm3, %ymm3         # Shift right 24 (equivalent to 56 from original 64-bit view due to packing)
                                      # Actually, vpmaddwd sums 4 bytes into 32-bit.
                                      # We need sum of 8 bytes.
                                      # Correction: Use vpsadbw against zero.

    # Better Horizontal Sum: PSADBW against zero sums 8 bytes -> 64-bit lane
    vpxor   %ymm4, %ymm4, %ymm4       # Zero register
    vpsadbw %ymm4, %ymm3, %ymm3       # Sum abs diff (bytes) -> 64-bit counts

    # Store 4 x int64_t counts
    vmovdqu %ymm3, (%rdx)
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_remainder:
    andq    $3, %rdi
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %rcx
    popcnt  %rcx, %rcx
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.section .rodata
.balign 32
.Lmask1: .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lmask2: .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lmask4: .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
.Lmask8: .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101

.size popcount, .-popcount
