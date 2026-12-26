/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 calling convention:
 *   %rdi = n, %xmm0 = alpha, %xmm1 = beta,
 *   %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y
 *
 * A and B are n x n row-major matrices; tmp, x, y are length n vectors.
 * y is written only, tmp is scratch.
 *
 * Implementation:
 *   For every row i we evaluate two dot products with x
 *     tmp[i] = A[i,:] . x          (4 doubles per step with 256-bit AVX)
 *     y[i]   = B[i,:] . x
 *   a 0..3 element scalar tail completes each row, and finally
 *     y[i] = alpha*tmp[i] + beta*y[i] is stored.
 * Only SSE2/AVX/AVX2 instructions are used (no AVX-512, no calls, no FMA
 * requirement), so it runs on any AVX-capable x86-64 CPU.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        /* save the callee-saved registers we use */
        pushq   %r12
        pushq   %r14
        pushq   %r15

        /* keep alpha and beta alive for the whole function */
        vmovaps %xmm0, %xmm12                 /* alpha */
        vmovaps %xmm1, %xmm13                 /* beta  */

        movq    %rdi, %r15                    /* r15 = n                      */
        leaq    0(,%rdi,8), %r11              /* r11 = 8*n = row stride       */
        movq    %rdi, %r12
        andq    $-4, %r12                     /* r12 = n & ~3 (vector limit)  */
        movq    %rdi, %r14                    /* rows remaining               */

        testq   %r15, %r15
        jle     .Ldone                        /* n <= 0: nothing to do        */

        .p2align 4
.Lrow:                                        /* rsi=row A, rdx=row B,
                                                 rcx=tmp[i], r9=y[i]          */
        vxorpd  %ymm5, %ymm5, %ymm5           /* accumulator for A[i,:].x     */
        vxorpd  %ymm6, %ymm6, %ymm6           /* accumulator for B[i,:].x     */
        xorq    %rdi, %rdi                    /* j = 0                        */

        testq   %r12, %r12
        je      .Lreduce                      /* n < 4: only scalar tail      */

        .p2align 4
.Lvec:                                        /* process 4 columns at a time */
        vmovupd (%rsi,%rdi,8), %ymm1          /* A[i][j..j+3]                 */
        vmovupd (%rdx,%rdi,8), %ymm2          /* B[i][j..j+3]                 */
        vmovupd (%r8,%rdi,8),  %ymm0          /* x[j..j+3]                    */
        vmulpd  %ymm0, %ymm1, %ymm3
        vmulpd  %ymm0, %ymm2, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6
        addq    $4, %rdi
        cmpq    %r12, %rdi
        jb      .Lvec

.Lreduce:                                     /* horizontalise the vectors   */
        vextractf128 $1, %ymm5, %xmm1
        vaddpd  %xmm1, %xmm5, %xmm3           /* (a0+a2, a1+a3)               */
        vhaddpd %xmm3, %xmm3, %xmm3           /* xmm3[0] = sum A[i,:].x       */

        vextractf128 $1, %ymm6, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4           /* xmm4[0] = sum B[i,:].x       */

        cmpq    %r15, %rdi
        jae     .Lstore                       /* no remainder column left     */

        .p2align 4
.Ltail:                                       /* scalar remainder, 1..3 elem */
        vmovsd  (%rsi,%rdi,8), %xmm1          /* A[i][j]                      */
        vmovsd  (%rdx,%rdi,8), %xmm2          /* B[i][j]                      */
        vmovsd  (%r8,%rdi,8),  %xmm5          /* x[j]                         */
        vmulsd  %xmm5, %xmm1, %xmm1
        vmulsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $1, %rdi
        cmpq    %r15, %rdi
        jb      .Ltail

.Lstore:
        vmovsd  %xmm3, (%rcx)                 /* tmp[i] = A[i,:].x            */
        vmulsd  %xmm3, %xmm12, %xmm3          /* alpha * tmp[i]               */
        vmulsd  %xmm4, %xmm13, %xmm4          /* beta  * B[i,:].x             */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)                  /* y[i]                         */

        addq    %r11, %rsi                    /* next row of A                */
        addq    %r11, %rdx                    /* next row of B                */
        addq    $8, %rcx                      /* ++tmp                        */
        addq    $8, %r9                       /* ++y                          */
        decq    %r14
        jne     .Lrow

.Ldone:
        vzeroupper                            /* leave a clean AVX state      */
        popq    %r15
        popq    %r14
        popq    %r12
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
