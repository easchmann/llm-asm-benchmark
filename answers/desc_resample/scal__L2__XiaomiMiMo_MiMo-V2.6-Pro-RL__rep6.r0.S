        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI argument passing:
 *   %rdi  = n   (long,      INTEGER class)
 *   %xmm0 = a   (double,    SSE class)
 *   %rsi  = x   (double *,  INTEGER class)
 *
 * Computes x[i] *= a for i = 0 .. n-1 (in place), n >= 1.
 *
 * Implementation: 8-wide main loop with AVX (2 x ymm), then 4-wide (ymm),
 * 2-wide (xmm) and scalar tails.  All loads/stores are unaligned (vmovupd /
 * vmovsd) so no alignment assumptions are made about x.
 */
scal:
        vbroadcastsd %xmm0, %ymm1       # ymm1 = [a a a a]; xmm1 = [a a]

        cmpq    $8, %rdi
        jl      .Ltail4
        .p2align 4

.Lloop8:                                # process 8 doubles per iteration
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lloop8

.Ltail4:                                # 4 remaining doubles: one ymm
        cmpq    $4, %rdi
        jl      .Ltail2
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdi

.Ltail2:                                # 2 remaining doubles: one xmm
        cmpq    $2, %rdi
        jl      .Ltail1
        vmovupd (%rsi), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi

.Ltail1:                                # 1 remaining double: scalar
        testq   %rdi, %rdi
        jle     .Ldone
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper                      # clean upper ymm state for callers
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
