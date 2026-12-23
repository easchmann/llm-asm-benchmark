# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V AMD64 ABI:
#   rdi = n    (n >= 1, 64-bit)
#   xmm0 = a   (double scalar)
#   rsi = x    (const double *)
#   rdx = y    (double *)
#
# Uses AVX (256-bit packed double) for the main loop, 4 doubles per
# iteration, plus a scalar tail for n mod 4 elements. No AVX-512.
# Leaf function: no callee-saved registers touched, no stack frame,
# no calls.

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # ymm1 = [a, a, a, a]  (AVX2 register-form broadcast)
        vbroadcastsd    %xmm0, %ymm1

        # rcx = n / 4      (number of full 4-double vector iterations)
        movq    %rdi, %rcx
        shrq    $2, %rcx
        # rdi = n % 4      (number of leftover scalar elements)
        andq    $3, %rdi

        # ---- main vector loop: 4 doubles per iteration ----
        testq   %rcx, %rcx
        jz      .Ltail
.Lvec:
        vmovupd (%rsi), %ymm2          # load x[i..i+3]
        vmulpd  %ymm1, %ymm2, %ymm2    # a * x[i..i+3]
        vaddpd  (%rdx), %ymm2, %ymm2   # + y[i..i+3]
        vmovupd %ymm2, (%rdx)          # store back into y
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Ltail:
        # ---- scalar tail: n mod 4 remaining elements ----
        testq   %rdi, %rdi
        jz      .Ldone
.Lscalar:
        vmovsd  (%rsi), %xmm2          # load x[i]
        vmulsd  %xmm0, %xmm2, %xmm2    # a * x[i]
        vaddsd  (%rdx), %xmm2, %xmm2   # + y[i]
        vmovsd  %xmm2, (%rdx)          # store back into y
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy
