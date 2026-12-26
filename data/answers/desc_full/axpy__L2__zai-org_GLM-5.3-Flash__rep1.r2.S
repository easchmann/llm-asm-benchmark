# void axpy(long n, double a, const double *x, double *y)
# y[i] = a*x[i] + y[i]
#
# System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y
# GNU as, AT&T syntax, x86-64 Linux.  Uses AVX/AVX2 (vbroadcastsd, vzeroupper).
# No calls, no AVX-512.

    .text
    .globl axpy
    .type   axpy, @function
    .p2align 4

axpy:
    # Broadcast the scalar multiplier into every lane of %ymm15.
    vbroadcastsd %xmm0, %ymm15

    # ---- Main loop: 8 doubles (two 256-bit vectors) per iteration ----
.Lmain_loop:
    cmpq    $8, %rdi
    jl      .Lrem

    vmulpd  (%rsi), %ymm15, %ymm0        # a * x[0..3]
    vmulpd  32(%rsi), %ymm15, %ymm1      # a * x[4..7]
    vaddpd  (%rdx), %ymm0, %ymm0         # + y[0..3]
    vaddpd  32(%rdx), %ymm1, %ymm1       # + y[4..7]
    vmovups %ymm0, (%rdx)
    vmovups %ymm1, 32(%rdx)

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     .Lmain_loop

    # ---- 4 doubles with one 256-bit vector ----
.Lrem:
    cmpq    $4, %rdi
    jl      .Lscalar

    vmulpd  (%rsi), %ymm15, %ymm0        # a * x[0..3]
    vaddpd  (%rdx), %ymm0, %ymm0         # + y[0..3]
    vmovups %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

    # ---- 1..3 remaining doubles, one at a time ----
.Lscalar:
    testq   %rdi, %rdi
    jz      .Ldone
.Lscalar_loop:
    vmulsd  (%rsi), %xmm15, %xmm1        # a * x[i]   (low 64 bits of %xmm15 = a)
    vaddsd  (%rdx), %xmm1, %xmm1         # + y[i]
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack, "", @progbits
