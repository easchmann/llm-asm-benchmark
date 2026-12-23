/*
 * popcount.S — AVX2 accelerated population count for arrays of uint64_t
 * System V AMD64 ABI, GNU assembler (AT&T syntax)
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i in 0..n-1: counts[i] = number of 1-bits in a[i]
 */

#include <linux/unistd.h>  /* not needed, but harmless */

.section .rodata
.align 32

/* 16-entry nibble popcount table (0..15) duplicated for both 128-bit lanes */
lut_vector:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

/* Low-nibble mask: 0x0F in every byte */
mask_low:
    .fill 32, 1, 0x0F

/* High-nibble mask: 0xF0 in every byte */
mask_high:
    .fill 32, 1, 0xF0

/* Scalar 16-byte lookup table (same as lut_vector low half) */
scalar_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* ------------------------------------------------------------
     * Argument registers (System V AMD64):
     *   RDI = n (long)
     *   RSI = a (const unsigned long *)
     *   RDX = counts (long *)
     * ------------------------------------------------------------ */

    /* ---- Setup loop counters ---- */
    mov     %rdi, %rcx            # RCX = n
    shr     $2, %rcx              # RCX = n/4  (vector iterations)
    mov     %rdi, %r8
    and     $3, %r8               # R8  = n%4  (scalar remainder)

    /* ---- Load constants into YMM registers (caller-saved) ---- */
    vmovdqu lut_vector(%rip), %ymm15   # nibble popcount LUT (keep in ymm15)
    vmovdqu mask_low(%rip),   %ymm13   # 0x0F mask
    vmovdqu mask_high(%rip),  %ymm14   # 0xF0 mask
    vxorpd  %ymm12, %ymm12, %ymm12     # YMM12 = all zeros

    /* ---- Vectorized main loop (4 elements per iteration) ---- */
    test    %rcx, %rcx
    jz      .Lscalar

.Lvector:
    /* Load 4 uint64_t (256 bits) from a */
    vmovdqu (%rsi), %ymm0

    /* ---- Low nibbles ---- */
    vmovdqu %ymm0, %ymm1
    vpand   %ymm13, %ymm1, %ymm1       # ymm1 = ymm0 & 0x0F
    vpshufb %ymm15, %ymm1, %ymm1       # ymm1 = LUT[ymm1]  (per 128-bit lane)

    /* ---- High nibbles ---- */
    vmovdqu %ymm0, %ymm2
    vpand   %ymm14, %ymm2, %ymm2       # ymm2 = ymm0 & 0xF0
    vpsrlw  $4, %ymm2, %ymm2           # ymm2 >>= 4
    vpshufb %ymm15, %ymm2, %ymm2       # ymm2 = LUT[ymm2]

    /* ---- Combine byte popcounts ---- */
    vpaddb  %ymm2, %ymm1, %ymm1        # ymm1 = popcount per byte

    /* ---- Horizontal sum: 8 bytes -> 64-bit count per element ---- */
    vpsadbw %ymm12, %ymm1, %ymm0       # ymm0 = 4 x 64-bit popcounts

    /* Store 4 int64_t results to counts */
    vmovdqu %ymm0, (%rdx)

    /* Advance pointers */
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector

    /* ---- Scalar remainder loop (1-3 elements) ---- */
.Lscalar:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %r9               # load element
    xor     %r10, %r10                # popcount accumulator = 0
    mov     $16, %r11                 # 16 nibbles per 64-bit word

.Lnibble_loop:
    mov     %r9, %rax
    and     $0xF, %rax                # isolate low nibble
    movzbl  scalar_lut(%rax), %eax    # lookup popcount
    add     %rax, %r10                # accumulate
    shr     $4, %r9                   # shift next nibble down
    dec     %r11
    jnz     .Lnibble_loop

    mov     %r10, (%rdx)              # store result

    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                        # clean upper YMM state for SSE callers
    ret

.size popcount, .-popcount
