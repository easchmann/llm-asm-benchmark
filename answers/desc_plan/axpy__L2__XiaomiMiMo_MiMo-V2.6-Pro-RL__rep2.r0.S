        .text
        .globl  axpy
        .type   axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * SysV AMD64:  n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 *
 * %rdi is used as the "remaining element count" (topped to n and counted down),
 * %rsi/%rdx are running pointers into x / y (advanced in lockstep).
 * No callee-saved register is touched, no stack frame, no calls.
 */

axpy:
        /* %ymm1 = [a, a, a, a]; its low half %xmm1 = [a, a] for the 128-bit tail */
        vbroadcastsd    %xmm0, %ymm1

        /* ---------- Phase A: 8 doubles per iteration (2 x 256-bit) ---------- */
        cmp     $8, %rdi
        jb      .Ltail4

.Lloop8:
        vmovupd (%rsi), %ymm2           /* x[i+0 .. i+3] */
        vmulpd  %ymm1, %ymm2, %ymm2     /* a * x         */
        vmovupd (%rdx), %ymm3           /* y[i+0 .. i+3] */
        vaddpd  %ymm3, %ymm2, %ymm2     /* a*x + y       */
        vmovupd %ymm2, (%rdx)

        vmovupd 32(%rsi), %ymm4         /* x[i+4 .. i+7] */
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd 32(%rdx), %ymm5         /* y[i+4 .. i+7] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 32(%rdx)

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        cmp     $8, %rdi
        jae     .Lloop8

        /* ---------- Phase B: 4 doubles (one 256-bit chunk) ---------- */
.Ltail4:
        cmp     $4, %rdi
        jb      .Ltail2

        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rdx), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi

        /* ---------- Phase C: 2 doubles (one 128-bit chunk) ---------- */
.Ltail2:
        cmp     $2, %rdi
        jb      .Ltail1

        vmovupd (%rsi), %xmm2           /* [x[i], x[i+1]] */
        vmulpd  %xmm1, %xmm2, %xmm2     /* [a,a] * x      */
        vmovupd (%rdx), %xmm3           /* [y[i], y[i+1]] */
        vaddpd  %xmm3, %xmm2, %xmm2
        vmovupd %xmm2, (%rdx)

        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

        /* ---------- Phase D: 1 double (scalar) ---------- */
.Ltail1:
        cmp     $1, %rdi
        jb      .Ldone

        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     /* a * x[i]            */
        vmovsd  (%rdx), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* a*x[i] + y[i]       */
        vmovsd  %xmm2, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section        .note.GNU-stack,"",@progbits
