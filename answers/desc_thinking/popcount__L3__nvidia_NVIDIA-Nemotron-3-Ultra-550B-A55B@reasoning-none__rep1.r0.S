#include <immintrin.h>

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */
.text
.globl popcount
.type popcount, @function
.align 16
popcount:
    # --- argument handling ---
    mov    %rdi, %rcx         # rcx = n (loop counter)
    test   %rcx, %rcx
    jle    .Ldone             # n <= 0 (should not happen per spec, but be safe)

    # --- constants in vector registers ---
    # xmm0 = 0x01010101010101010101010101010101  (byte-wise 1s)
    # xmm1 = 0x0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F  (nibble mask)
    vpcmpeqb %xmm0, %xmm0, %xmm0
    vpsubb   .Lc_neg1(%rip), %xmm0, %xmm0       # xmm0 = 0x01...
    vmovdqa  .Lc_0f(%rip), %xmm1                # xmm1 = 0x0F...

    # xmm2 = popcount lookup for low nibble (16-byte table)
    # xmm3 = popcount lookup for high nibble (16-byte table)
    vmovdqa  .Llut_lo(%rip), %xmm2
    vmovdqa  .Llut_hi(%rip), %xmm3

    # ymm4 = 0x0101... (256-bit broadcast of byte 1)
    vpcmpeqb %ymm4, %ymm4, %ymm4
    vpsubb   .Lc_neg1_256(%rip), %ymm4, %ymm4

    # ymm5 = 0x0F0F... (256-bit nibble mask)
    vmovdqa  .Lc_0f_256(%rip), %ymm5

    # ymm6/7 = 256-bit lookup tables (same as xmm2/3 but duplicated)
    vinsertf128 $0, %xmm2, %ymm6, %ymm6
    vinsertf128 $1, %xmm2, %ymm6, %ymm6
    vinsertf128 $0, %xmm3, %ymm7, %ymm7
    vinsertf128 $1, %xmm3, %ymm7, %ymm7

    # --- vectorized main loop (process 32 elements = 4 YMM registers per iteration) ---
    xor    %rax, %rax         # index = 0
.Lvec_loop:
    cmp    $32, %rcx
    jl     .Lvec_done

    # Load 4 YMM registers (32 x 64-bit elements) from a
    vmovdqu  (%rsi,%rax,8), %ymm0
    vmovdqu  32(%rsi,%rax,8), %ymm1
    vmovdqu  64(%rsi,%rax,8), %ymm2
    vmovdqu  96(%rsi,%rax,8), %ymm3

    # Popcount each YMM register -> 4 YMM results in ymm8-ymm11
    vpopcnt_ymm %ymm0, %ymm8, %ymm4, %ymm5, %ymm6, %ymm7
    vpopcnt_ymm %ymm1, %ymm9, %ymm4, %ymm5, %ymm6, %ymm7
    vpopcnt_ymm %ymm2, %ymm10, %ymm4, %ymm5, %ymm6, %ymm7
    vpopcnt_ymm %ymm3, %ymm11, %ymm4, %ymm5, %ymm6, %ymm7

    # Horizontal sum each YMM to 4 x 64-bit counts
    vpopcnt_hsum_ymm %ymm8, %xmm8
    vpopcnt_hsum_ymm %ymm9, %xmm9
    vpopcnt_hsum_ymm %ymm10, %xmm10
    vpopcnt_hsum_ymm %ymm11, %xmm11

    # Store 4 x 64-bit counts to counts
    vmovq    %xmm8, (%rdx,%rax,8)
    vmovq    %xmm9, 8(%rdx,%rax,8)
    vmovq    %xmm10, 16(%rdx,%rax,8)
    vmovq    %xmm11, 24(%rdx,%rax,8)

    add    $32, %rax
    sub    $32, %rcx
    jmp    .Lvec_loop

.Lvec_done:
    # --- scalar cleanup loop ---
    test   %rcx, %rcx
    jz     .Ldone

.Lscalar_loop:
    mov    (%rsi,%rax,8), %r8
    popcnt %r8, %r8
    mov    %r8, (%rdx,%rax,8)
    inc    %rax
    dec    %rcx
    jnz    .Lscalar_loop

.Ldone:
    vzeroupper
    ret

# --- Macro: popcnt for one YMM register (input %1, output %2, temps %3-%6) ---
.macro vpopcnt_ymm src dst c1 c_mask lut_lo lut_hi
    vmovdqa  \src, \dst
    vpand    \c_mask, \dst, \dst            # low nibbles
    vpshufb  \lut_lo, \dst, \dst            # lookup low
    vmovdqa  \src, %\dst+1                  # copy src to next temp (use %ymmN+1)
    vpsrlb   $4, %\dst+1                    # high nibbles
    vpand    \c_mask, %\dst+1, %\dst+1
    vpshufb  \lut_hi, %\dst+1, %\dst+1      # lookup high
    vpaddb   %\dst+1, \dst, \dst            # sum low+high -> bytes
    vpsadbw  \c1, \dst, \dst                # sum bytes to 64-bit lanes
.endm

# --- Macro: horizontal sum of 4 x 64-bit lanes in YMM -> low 64 bits of XMM ---
.macro vpopcnt_hsum_ymm src dst
    vextracti128 $1, \src, %\dst+1          # high 128
    vpaddq   %\dst+1, \src, \src            # add high to low
    vpsrldq  $8, \src, %\dst+1              # shift lane 1 to lane 0
    vpaddq   %\dst+1, \src, \src            # add lane 1
    vpsrldq  $4, \src, %\dst+1              # shift lane 2/3 remnants (actually lane 2 now at offset 8? careful)
    # Better: use vphaddq twice
    vphaddq  \src, \src, \src               # lane0+=lane1, lane2+=lane3
    vphaddq  \src, \src, \src               # lane0+=lane2
    vmovq    \src, \dst
.endm

# --- Constant data ---
.section .rodata
.align 32
.Lc_neg1:        .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
.Lc_0f:          .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
.Llut_lo:        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Llut_hi:        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lc_neg1_256:    .fill 32, 1, 0xFF
.Lc_0f_256:      .fill 32, 1, 0x0F

.size popcount, .-popcount
