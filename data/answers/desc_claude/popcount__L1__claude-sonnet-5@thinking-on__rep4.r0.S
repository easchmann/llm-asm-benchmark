# void popcount(long n, const unsigned long *a, long *counts)
#
# SysV AMD64: rdi = n, rsi = a, rdx = counts
#
# Uses AVX2 to compute bit-population counts 4 elements at a time using a
# SWAR bit-counting trick, finishing the per-byte -> per-lane reduction with
# VPSADBW (sum of absolute differences against zero == sum of the bytes).
# The remaining 0-3 elements are handled with the same SWAR trick using
# scalar GPR instructions.

    .section .text
    .globl popcount
    .type popcount, @function
popcount:
    movq    %rdi, %rcx
    andq    $-4, %rcx          # rcx = largest multiple of 4 <= n
    xorq    %rax, %rax         # rax = loop index i

    movabsq $0x5555555555555555, %r8
    vmovq   %r8, %xmm0
    vpbroadcastq %xmm0, %ymm0       # ymm0 = m1

    movabsq $0x3333333333333333, %r8
    vmovq   %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1       # ymm1 = m2

    movabsq $0x0f0f0f0f0f0f0f0f, %r8
    vmovq   %r8, %xmm2
    vpbroadcastq %xmm2, %ymm2       # ymm2 = m4

    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = 0

    cmpq    %rcx, %rax
    jae     .Lscalar_start

.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm4        # v = a[i..i+3]

    vpsrlq  $1, %ymm4, %ymm5
    vpand   %ymm0, %ymm5, %ymm5
    vpsubq  %ymm5, %ymm4, %ymm4         # v -= (v>>1) & m1

    vpsrlq  $2, %ymm4, %ymm5
    vpand   %ymm1, %ymm5, %ymm5
    vpand   %ymm1, %ymm4, %ymm4
    vpaddq  %ymm5, %ymm4, %ymm4         # v = (v & m2) + ((v>>2) & m2)

    vpsrlq  $4, %ymm4, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm4
    vpand   %ymm2, %ymm4, %ymm4         # v = (v + (v>>4)) & m4  (per-byte counts)

    vpsadbw %ymm3, %ymm4, %ymm4         # sum of 8 bytes per 64-bit lane -> counts

    vmovdqu %ymm4, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

.Lscalar_start:
    vzeroupper
    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar_loop:
    movq    (%rsi,%rax,8), %r9

    movq    %r9, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %r9

    movq    %r9, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %r10
    andq    %r11, %r9
    addq    %r10, %r9

    movq    %r9, %r10
    shrq    $4, %r10
    addq    %r10, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    andq    %r11, %r9

    movabsq $0x0101010101010101, %r11
    imulq   %r11, %r9
    shrq    $56, %r9

    movq    %r9, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size popcount, .-popcount
