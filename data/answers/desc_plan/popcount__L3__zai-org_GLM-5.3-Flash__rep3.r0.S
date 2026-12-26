# void popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# AVX2 SWAR popcount, 4 elements per iteration, scalar popcnt tail.

    .text
    .globl popcount
    .type   popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts

    # Loop-invariant setup: zero vector and the three SWAR byte masks.
    vpxor   %ymm3, %ymm3, %ymm3
    vmovdqa .Lmask55(%rip), %ymm5
    vmovdqa .Lmask33(%rip), %ymm6
    vmovdqa .Lmask0f(%rip), %ymm7

.Lvec_loop:
    # Loop while at least 4 elements remain.
    cmp     $4, %rdi
    jb      .Ltail

    # Load 32 bytes = 4 unsigned longs (alignment of a is not guaranteed).
    vmovdqu (%rsi), %ymm0

    # Per-64-bit-lane SWAR popcount; all four elements stay independent.
    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm6, %ymm0, %ymm0
    vpand   %ymm6, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # x = (x + (x >> 4)) & 0x0f0f...
    # Now every byte of each 64-bit lane holds the count of set bits (0..8)
    # in the corresponding nibble group of the original element.
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # Horizontal byte sum within each 64-bit lane:
    # each qword lane ends up with the 0..64 bit count in its low byte,
    # the remaining bytes zero (correct nonnegative long representation).
    vpsadbw %ymm3, %ymm0, %ymm0

    # Store all four counts at once (alignment of counts is not guaranteed).
    vmovdqu %ymm0, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jae     .Lvec_loop

.Ltail:
    # rdi = n mod 4 in 0..3; skip the scalar loop entirely if 0.
    test    %rdi, %rdi
    jz      .Ldone
    mov     %rdi, %rcx
.Ltail_loop:
    mov     (%rsi), %rax
    popcntq %rax, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .align 32
.Lmask55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
.Lmask33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
