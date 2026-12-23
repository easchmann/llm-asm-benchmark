/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * Computes y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 * System V AMD64 ABI entry state:
 *   levels: n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
 *
 * No calls, no stack frame, only caller-saved registers are used.
 * SSE2 + AVX only are required (VBROADCASTSD with a register source is
 * AVX2 and is allowed); no AVX-512, no FMA (mul + add kept separate so
 * the result matches plain C rounding of `a*x+y`).
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        vmovddup    %xmm0, %xmm5            /* xmm5 = (a, a)               */
        vbroadcastsd %xmm0, %ymm0           /* ymm0 = (a, a, a, a)         */

        movq        %rdi, %r9
        andq        $7, %r9                 /* r9  = n & 7                 */
        shrq        $3, %rdi                /* rdi = n / 8                 */
        jz          .Ltail                  /* no 8-element chunk at all   */

        movq        %rdi, %rax
        shlq        $6, %rax                /* 64 * (n/8) bytes            */
        leaq        (%rsi, %rax), %r10      /* main-loop end pointer (x)   */

        /* ---- main loop: 8 doubles (2 x 32 bytes) per iteration ------- */
        .p2align 4
.Lloop:
        vmovupd     (%rsi), %ymm1           /* x[0:3]                      */
        vmovupd     (%rdx), %ymm2           /* y[0:3]                      */
        vmulpd      %ymm0, %ymm1, %ymm1     /* a * x[0:3]                  */
        vaddpd      %ymm2, %ymm1, %ymm1     /* a*x + y                     */
        vmovupd     %ymm1, (%rdx)

        vmovupd     32(%rsi), %ymm3         /* x[4:7]                      */
        vmovupd     32(%rdx), %ymm4         /* y[4:7]                      */
        vmulpd      %ymm0, %ymm3, %ymm3
        vaddpd      %ymm4, %ymm3, %ymm3
        vmovupd     %ymm3, 32(%rdx)

        addq        $64, %rsi
        addq        $64, %rdx
        cmpq        %r10, %rsi
        jb          .Lloop

        /* ---- tail: n & 7 remaining elements (4 + 2 + 1 bits) --------- */
.Ltail:
        testb       $4, %r9b                /* >= 4 elements left          */
        jz          .Ltail2
        vmovupd     (%rsi), %ymm1
        vmovupd     (%rdx), %ymm2
        vmulpd      %ymm0, %ymm1, %ymm1
        vaddpd      %ymm2, %ymm1, %ymm1
        vmovupd     %ymm1, (%rdx)
        addq        $32, %rsi
        addq        $32, %rdx

.Ltail2:
        testb       $2, %r9b                /* 2 elements left             */
        jz          .Ltail1
        vmovupd     (%rsi), %xmm1
        vmovupd     (%rdx), %xmm2
        vmulpd      %xmm5, %xmm1, %xmm1     /* (a,a) * x[0:1]              */
        vaddpd      %xmm2, %xmm1, %xmm1
        vmovupd     %xmm1, (%rdx)
        addq        $16, %rsi
        addq        $16, %rdx

.Ltail1:
        testb       $1, %r9b                /* 1 element left              */
        jz          .Ldone
        vmovsd      (%rsi), %xmm1
        vmulsd      %xmm5, %xmm1, %xmm1     /* a * x                       */
        vmovsd      (%rdx), %xmm2
        vaddsd      %xmm2, %xmm1, %xmm1     /* a*x + y                     */
        vmovsd      %xmm1, (%rdx)

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
