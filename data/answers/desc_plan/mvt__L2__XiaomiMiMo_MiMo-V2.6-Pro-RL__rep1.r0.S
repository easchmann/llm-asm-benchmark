/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1 = x1 + A   * y_1
 *   x2 = x2 + A^T * y_2
 *
 * A is n x n row-major.  Outer loop runs over rows of A; for each row both
 * products are computed while streaming that row once:
 *   - one dot product of the row with y_1 gives the contribution to x1[i]
 *   - a vector "axpy" of the row times y_2[i] updates all of x2
 * so A is fetched with unit stride in both parts.
 *
 * x86-64, System V, GNU assembler (AT&T).  AVX / SSE2-class ops only
 * (no FMA, no AVX-512, no calls).
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n                       */
        leaq    (,%r12,8), %r13         /* r13 = row stride = 8*n bytes  */
        movq    %r12, %rbx
        shrq    $2, %rbx                /* rbx = q = n >> 2              */
        movq    %rdx, %r15              /* r15 = x2 base                 */
        movq    %rsi, %r14              /* r14 = running x1[i] pointer   */
        movq    %r9, %r10               /* r10 = running row base of A   */
        movq    %r8, %r9                /* r9  = running y_2[i] pointer  */
        movq    %rcx, %r8               /* r8  = y_1 base (constant)     */
        movq    %r12, %r11              /* r11 = row counter             */

        testq   %r11, %r11
        jz      .Ldone

        .p2align 4
.Lrow:
        vbroadcastsd (%r9), %ymm4       /* ymm4 = {y_2[i], y_2[i], y_2[i], y_2[i]} */
        vxorpd  %ymm0, %ymm0, %ymm0     /* dot accumulator (4 lanes)     */
        vxorpd  %ymm5, %ymm5, %ymm5     /* 2-wide tail accumulator       */
        vxorpd  %ymm8, %ymm8, %ymm8     /* scalar tail product accumulator */

        movq    %r10, %rdx              /* rdx = &A[i][0]                */
        movq    %r8, %rcx               /* rcx = &y_1[0]                 */
        movq    %r15, %rax              /* rax = &x2[0]                  */
        movq    %rbx, %rdi              /* rdi = q                       */
        movq    %r12, %rsi
        andq    $3, %rsi                /* rsi = m = n & 3               */

        testq   %rdi, %rdi
        jz      .Ltail

        .p2align 4
.Lvec:                                  /* 4 doubles per iteration       */
        vmovupd (%rdx), %ymm1           /* A[i][j .. j+3]                */
        vmovupd (%rcx), %ymm2           /* y_1[j .. j+3]                 */
        vmulpd  %ymm2, %ymm1, %ymm6     /* product, then add (no FMA)    */
        vaddpd  %ymm6, %ymm0, %ymm0     /* dot accumulator               */
        vmovupd (%rax), %ymm3           /* x2[j .. j+3]                  */
        vmulpd  %ymm4, %ymm1, %ymm6     /* A row * broadcast y_2[i]      */
        vaddpd  %ymm6, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)           /* x2[j .. j+3] += ...           */
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %rax
        decq    %rdi
        jnz     .Lvec

.Ltail:
        cmpq    $2, %rsi
        jl      .Lscalar                /* m = 0 or 1: no 2-wide block   */

        vmovupd (%rdx), %xmm1           /* 2 doubles of A[i][.]          */
        vmovupd (%rcx), %xmm2           /* 2 doubles of y_1[.]           */
        vmulpd  %xmm2, %xmm1, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5     /* accumulates lanes 0,1         */
        vmovupd (%rax), %xmm3           /* 2 doubles of x2[.]            */
        vmulpd  %xmm4, %xmm1, %xmm6     /* uses lanes 0,1 of broadcast   */
        vaddpd  %xmm6, %xmm3, %xmm3
        vmovupd %xmm3, (%rax)
        addq    $16, %rdx
        addq    $16, %rcx
        addq    $16, %rax
        subq    $2, %rsi

.Lscalar:
        testq   %rsi, %rsi
        jz      .Lreduce                /* m = 0: nothing left           */

        vmovsd  (%rdx), %xmm1           /* single A element              */
        vmovsd  (%rcx), %xmm2           /* single y_1 element            */
        vmulsd  %xmm2, %xmm1, %xmm8     /* product (lane 0; upper zeroed)*/
        vmovsd  (%rax), %xmm3           /* single x2 element             */
        vmulsd  %xmm4, %xmm1, %xmm6     /* x uses lane 0 of the broadcast*/
        vaddsd  %xmm6, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)

.Lreduce:
        vaddpd  %ymm5, %ymm5, %ymm7     /* dummy-free folding of tails:  */
        vaddpd  %ymm0, %ymm5, %ymm0     /*   ymm0 += ymm5 (2-wide tail)  */
        vextractf128 $1, %ymm0, %xmm7   /* sum the two 128-bit halves    */
        vaddpd  %xmm7, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm7   /* xmm7[0] = xmm0[1]             */
        vaddsd  %xmm7, %xmm0, %xmm0     /* total of the 4 lanes          */
        vaddsd  %xmm8, %xmm0, %xmm0     /* plus the scalar element       */
        vmovsd  (%r14), %xmm1           /* x1[i]                         */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14)           /* x1[i] += dot product          */

        addq    %r13, %r10              /* next row of A                 */
        addq    $8, %r14                /* x1[i+1]                       */
        addq    $8, %r9                 /* y_2[i+1]                      */
        decq    %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
