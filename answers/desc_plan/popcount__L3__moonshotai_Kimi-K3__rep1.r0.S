    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
    # r8 = floor(n / 4) * 32  (byte limit of the vectorized portion)
    movq    %rdi, %r8
    andq    $-4, %r8
    shlq    $3, %r8

    # r9 = n % 4  (number of tail elements)
    movq    %rdi, %r9
    andq    $3, %r9

    # rcx = current byte offset into a and counts
    xorl    %ecx, %ecx

    # ymm8 = nibble-popcount LUT duplicated in both 128-bit lanes
    # ymm9 = 0x0f in every byte
    # ymm10 = all zeroes (for VPSADBW)
    vmovdqu .Lpopcnt_lut(%rip), %ymm8
    vmovdqu .Lnibble_mask(%rip), %ymm9
    vpxor   %xmm10, %xmm10, %xmm10

    # Skip the main loop when there is no complete group of 4 elements.
    testq   %r8, %r8
    je      .Ltail_test

    .p2align 4
.Lvector_loop:
    # Process 4 qwords (indices rcx/8 .. rcx/8+3) per iteration.
    vmovdqu (%rsi,%rcx), %ymm0

    # Low nibble of every byte.
    vpand   %ymm9, %ymm0, %ymm1

    # High nibble of every byte: shift each 16-bit unit right by 4,
    # then mask off the bits that crossed byte boundaries.
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm9, %ymm2, %ymm2

    # Per-lane LUT lookup: nibble value -> its popcount (0..4).
    vpshufb %ymm1, %ymm8, %ymm1
    vpshufb %ymm2, %ymm8, %ymm2

    # Per-byte popcounts (0..8), then sum each group of 8 bytes
    # into one 64-bit result (0..64) per input qword.
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm10, %ymm1, %ymm1

    vmovdqu %ymm1, (%rdx,%rcx)

    addq    $32, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

.Ltail_test:
    testq   %r9, %r9
    je      .Ldone

.Ltail_loop:
    # One qword per iteration; the VEX 64-bit load zeroes the upper
    # bytes, so only the first 64-bit sum is meaningful (and stored).
    vmovq   (%rsi,%rcx), %xmm0

    vpand   %xmm9, %xmm0, %xmm1
    vpsrlw  $4, %xmm0, %xmm2
    vpand   %xmm9, %xmm2, %xmm2

    vpshufb %xmm1, %xmm8, %xmm1
    vpshufb %xmm2, %xmm8, %xmm2

    vpaddb  %xmm2, %xmm1, %xmm1
    vpsadbw %xmm10, %xmm1, %xmm1

    vmovq   %xmm1, (%rdx,%rcx)

    addq    $8, %rcx
    decq    %r9
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lpopcnt_lut:
    # popcount of each 4-bit value 0..15, duplicated for both YMM lanes
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:
    .fill   32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
