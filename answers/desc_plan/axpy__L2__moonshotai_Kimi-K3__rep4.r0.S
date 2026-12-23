# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#
# Computes y[i] = a * x[i] + y[i] for i in [0, n).
# Uses 256-bit AVX math (4 doubles/vector), unrolled x4 (16 doubles/iter),
# then a 4-wide vector loop, then a scalar tail. No AVX-512, no FMA,
# no calls, no callee-saved register use.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # ---- derive loop counts from n (no division) ----
    movq    %rdi, %rcx
    shrq    $4, %rcx              # rcx = n >> 4          (16-elem iterations)
    movq    %rdi, %r8
    shrq    $2, %r8
    andq    $3, %r8               # r8  = (n >> 2) & 3    (4-elem iterations)
    movq    %rdi, %rax
    andq    $3, %rax              # rax = n & 3           (scalar tail count)

    # broadcast a into all four lanes of ymm0;
    # low lane stays a, so xmm0 still serves as the scalar multiplier
    vbroadcastsd %xmm0, %ymm0

    # ---- Stage A: 16 elements per iteration (4x unrolled vectors) ----
    testq   %rcx, %rcx
    je      .Lstage4
.Lloop16:
    vmovupd 0(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 0(%rdx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rdx)

    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%rdx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%rdx)

    vmovupd 64(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 64(%rdx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 64(%rdx)

    vmovupd 96(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 96(%rdx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 96(%rdx)

    addq    $128, %rsi            # 16 doubles = 128 bytes
    addq    $128, %rdx
    decq    %rcx
    jne     .Lloop16

    # ---- Stage B: 4 elements per iteration (single vector) ----
.Lstage4:
    testq   %r8, %r8
    je      .Ltail
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rsi             # 4 doubles = 32 bytes
    addq    $32, %rdx
    decq    %r8
    jne     .Lloop4

    # ---- Stage C: scalar tail (0..3 elements), VEX-encoded SSE ops ----
.Ltail:
    testq   %rax, %rax
    je      .Ldone
.Lloop1:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = x[i] * a
    vmovsd  (%rdx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2   # xmm2 = y[i] + a*x[i]
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .Lloop1

.Ldone:
    vzeroupper                    # avoid SSE/AVX transition stalls for caller
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
