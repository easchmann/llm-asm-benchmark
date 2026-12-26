# void scal(long n, double a, double *x)
#   n   -> %rdi
#   a   -> %xmm0
#   x   -> %rsi
#
# x[i] = a * x[i] for 0 <= i < n. Uses AVX/AVX2 (no AVX-512).
# Processes 8 doubles per iteration, then a 4-double step, then a scalar tail.

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Lret                   # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}

    movq    %rdi, %rcx
    shrq    $3, %rcx                # rcx = n / 8
    jz      .Lcheck4

.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8

.Lcheck4:
    testq   $4, %rdi
    jz      .Ltail
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi

.Ltail:
    andq    $3, %rdi                # rdi = n % 4
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
.Lret:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
