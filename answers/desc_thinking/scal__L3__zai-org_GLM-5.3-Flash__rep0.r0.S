    .text
    .globl  scal
    .type   scal, @function
    .align  16
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    vbroadcastsd %xmm0, %ymm0        /* ymm0 = { a, a, a, a } */
    movq    %rdi, %rax               /* rax = remaining element count */

    cmpq    $16, %rax
    jge     .Lvec

.Lscalar2:
    testq   %rax, %rax
    je      .Ldone

    cmpq    $1, %rax
    je      .Lscalar1

.Lloop2:
    vmovupd (%rsi), %xmm1            /* 2 doubles */
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rax
    jg      .Lloop2
    jmp     .Ldone

.Lscalar1:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    jmp     .Ldone

    .align  16
.Lvec:
.Lloop8:
    vmovupd   (%rsi), %ymm1          /* 4 doubles */
    vmovupd  32(%rsi), %ymm2
    vmulpd   %ymm0, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  %ymm1, (%rsi)
    vmovupd  %ymm2, 32(%rsi)

    vmovupd  64(%rsi), %ymm1          /* 4 more doubles */
    vmovupd  96(%rsi), %ymm2
    vmulpd   %ymm0, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  %ymm1, 64(%rsi)
    vmovupd  %ymm2, 96(%rsi)

    addq     $128, %rsi
    subq     $16, %rax
    cmpq     $16, %rax
    jge      .Lloop8

    /* now 0 <= rax <= 15: bit-unrolling table for any remainder */
    testq   %rax, %rax
    je      .Ldone
    testq   $1, %rax
    je      .Lno1
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
.Lno1:
    testq   $2, %rax
    je      .Lno2
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
.Lno2:
    testq   $4, %rax
    je      .Lno4
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
.Lno4:
    testq   $8, %rax
    je      .Ldone
    vmovupd   (%rsi), %ymm1
    vmovupd  32(%rsi), %ymm2
    vmulpd   %ymm0, %ymm1, %ymm1
    vmulpd   %ymm0, %ymm2, %ymm2
    vmovupd  %ymm1, (%rsi)
    vmovupd  %ymm2, 32(%rsi)

.Ldone:
    vzeroupper
    ret
.Lsize:
    .size scal, .Lsize-scal
