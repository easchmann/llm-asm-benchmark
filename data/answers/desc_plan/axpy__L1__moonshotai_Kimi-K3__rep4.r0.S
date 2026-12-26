# axpy.S -- x86-64 GNU as, AT&T syntax, System V AMD64 ABI
#
# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#
# Computes y[i] = a*x[i] + y[i] for i in [0, n), n >= 1, x and y non-overlapping.
# Uses AVX 256-bit packed-double ops (4 elements/iter) plus a 0..3 iteration
# scalar VEX tail. Nothing callee-saved is touched; no stack frame.

        .text
        .globl  axpy
        .type   axpy, @function

axpy:
        vbroadcastsd    %xmm0, %ymm1    # ymm1 = {a,a,a,a}; low lane xmm1 = a

        movq    %rdi, %rcx              # rcx = n >> 2  (full 4-double vectors)
        shrq    $2, %rcx
        andq    $3, %rdi                # rdi = n & 3   (scalar remainder, 0..3)

        testq   %rcx, %rcx
        jz      .Ltail                  # skip vector loop when n < 4

.Lvec:                                  # 4 doubles/iter, 32-byte stride
        vmovupd (%rsi), %ymm0           # x block
        vmulpd  %ymm1, %ymm0, %ymm0     # a * x
        vmovupd (%rdx), %ymm2           # y block
        vaddpd  %ymm0, %ymm2, %ymm2     # a*x + y (separate rounding, no FMA)
        vmovupd %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone                  # nothing left when n % 4 == 0

.Lscalar:                               # 1 double/iter, 8-byte stride, VEX only
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2     # low lane of ymm1 carries a
        vmovsd  (%rdx), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper                      # avoid SSE/AVX transition penalties
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
