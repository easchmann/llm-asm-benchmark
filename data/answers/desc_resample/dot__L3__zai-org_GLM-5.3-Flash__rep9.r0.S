# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0
#
# Computes the dot product of x and y. Uses an AVX vector main loop
# (4 doubles per iteration) plus a scalar remainder loop.

        .text
        .globl  dot
        .type   dot, @function
dot:
        # xmm0 holds the scalar accumulator (low 64 bits meaningful)
        vxorpd  %xmm0, %xmm0, %xmm0
        # ymm4 holds the vector accumulator
        vxorpd  %xmm4, %xmm4, %xmm4

        # Main loop: process 4 doubles at a time while n >= 4
.Lvec:
        cmpq    $4, %rdi
        jb      .Ltail

        vmovupd (%rsi), %ymm1          # x[i..i+3]
        vmovupd (%rdx), %ymm2          # y[i..i+3]
        vmulpd  %ymm2, %ymm1, %ymm1    # x[i+k] * y[i+k]
        vaddpd  %ymm1, %ymm4, %ymm4    # accumulate

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .Lvec

        # Remainder: fewer than 4 elements left, do them one at a time
.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        vmovsd  (%rsi), %xmm1          # x[i]
        vmulsd  (%rdx), %xmm1, %xmm1   # x[i] * y[i]
        vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        # Fold the vector accumulator into the scalar accumulator
        vaddsd  %xmm4, %xmm0, %xmm0

        vzeroupper
        ret
        .size   dot, .-dot
