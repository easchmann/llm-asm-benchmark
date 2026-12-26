/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64:
 *   rdi = n  (>= 1)
 *   rsi = a      (n 64-bit elements, input)
 *   rdx = counts (n 64-bit elements, output only, non-overlapping with a)
 *
 * Strategy:
 *   Main loop: AVX2, 4 qwords per iteration. Per-byte popcounts via a
 *   vpshufb nibble LUT (low nibble + high nibble), then vpsadbw against
 *   zero to sum the 8 byte-counts of each qword into a 64-bit count.
 *   Tail (n % 4 elements): scalar SWAR popcount, baseline x86-64 only.
 *
 * No callee-saved registers are touched, no calls, no stack usage.
 */
    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    movq    %rdi, %r8
    andq    $-4, %r8                # n4 = n rounded down to a multiple of 4
    xorl    %ecx, %ecx              # i = 0

    vmovdqa .L_lut(%rip), %ymm4     # popcount(nibble) table, duplicated lanes
    vmovdqa .L_mask0f(%rip), %ymm5  # 0x0f in all 32 bytes
    vpxor   %ymm6, %ymm6, %ymm6     # zero (vpsadbw partner)

    cmpq    %r8, %rcx
    jae     .L_tail_setup           # n < 4: skip vector loop

    .p2align 4
.L_vec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # 4 qwords of a
    vpand   %ymm5, %ymm0, %ymm1     # low nibble of each byte
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2     # high nibble of each byte
    vpshufb %ymm1, %ymm4, %ymm1     # popcount(low nibbles)
    vpshufb %ymm2, %ymm4, %ymm2     # popcount(high nibbles)
    vpaddb  %ymm2, %ymm1, %ymm1     # per-byte popcounts (0..8)
    vpsadbw %ymm6, %ymm1, %ymm1     # per-qword sums: popcounts (0..64)
    vmovdqu %ymm1, (%rdx,%rcx,8)    # store 4 counts
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .L_vec_loop

.L_tail_setup:
    movabs  $0x5555555555555555, %r9
    movabs  $0x3333333333333333, %r10
    movabs  $0x0f0f0f0f0f0f0f0f, %r11
    cmpq    %rdi, %rcx
    jae     .L_exit                 # n % 4 == 0: nothing left

.L_tail_loop:
    movq    (%rsi,%rcx,8), %rax     # SWAR popcount of one qword
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax               # x -= (x >> 1) & M1
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %rax
    andq    %r10, %r8
    addq    %r8, %rax               # x = (x & M2) + ((x >> 2) & M2)
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax              # x = (x + (x >> 4)) & M4  (bytes 0..8)
    movq    %rax, %r8
    shrq    $8, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $16, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $32, %r8
    addq    %r8, %rax               # byte 0 = total (<= 64, no carries)
    andq    $127, %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .L_tail_loop

.L_exit:
    vzeroupper
    ret
    .size   popcount, . - popcount

    .section .rodata
    .p2align 5
.L_lut:                             # popcount of each nibble value 0..15
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.L_mask0f:
    .fill   32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
