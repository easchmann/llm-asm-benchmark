# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64: %rdi = n, %rsi = a, %rdx = counts
# Computes popcount of each 64-bit element of a into counts.
#
# Vector body: AVX2 SWAR popcount over 4 x 64-bit lanes per iteration,
# finished with vpsadbw to sum the per-byte nibble counts within each
# 64-bit lane.  Scalar remainder loop uses the same SWAR algorithm.

    .section .rodata
    .align 32
.LC_M1:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
.LC_M2:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
.LC_M4:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    # %rdi = n, %rsi = a, %rdx = counts
    movq    %rdi, %rcx
    andq    $-4, %rcx               # number of elements handled by the AVX2 loop
    movq    %rdi, %r8
    andq    $3, %r8                 # remainder (0..3)

    vpxor   %xmm3, %xmm3, %xmm3     # zero vector for vpsadbw

    testq   %rcx, %rcx
    jz      .Ltail

    vmovdqu .LC_M1(%rip), %ymm5     # 0x55... masks
    vmovdqu .LC_M2(%rip), %ymm6     # 0x33... masks
    vmovdqu .LC_M4(%rip), %ymm7     # 0x0f... masks

.Lvloop:
    vmovdqu (%rsi), %ymm0           # load 4 x uint64

    # v = v - ((v >> 1) & 0x5555...)
    vmovdqa %ymm0, %ymm1
    vpsrlq  $1, %ymm1, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    vpand   %ymm6, %ymm0, %ymm1
    vpsrlq  $2, %ymm0, %ymm2
    vpand   %ymm6, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm0

    # v = (v + (v >> 4)) & 0x0f0f...   -> per-byte nibble counts
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # sum the 8 bytes of each 64-bit lane (each <= 8, total <= 64)
    vpsadbw %ymm3, %ymm0, %ymm0     # per-lane popcount in 16-bit fields

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jnz     .Lvloop

.Ltail:
    testq   %r8, %r8
    jz      .Ldone
.Ltloop:
    movq    (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555...)
    movabsq $0x5555555555555555, %r10
    movq    %rax, %r9
    shrq    %r9
    andq    %r10, %r9
    subq    %r9, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movabsq $0x3333333333333333, %r10
    movq    %rax, %r9
    shrq    $2, %r9
    andq    %r10, %r9
    andq    %r10, %rax
    addq    %r9, %rax

    # v = (v + (v >> 4)) & 0x0f0f...
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    %r10, %rax

    # multiply-accumulate bytes, take top byte
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Ltloop

.Ldone:
    vzeroupper
    ret

    .size   popcount, . - popcount
