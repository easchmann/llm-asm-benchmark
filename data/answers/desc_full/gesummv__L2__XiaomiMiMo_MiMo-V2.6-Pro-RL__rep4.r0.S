/* ------------------------------------------------------------------
 * void gesummv(long n,
 *              double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 * Computes   y = alpha * (A * x) + beta * (B * x)
 *
 * A, B : n x n matrices, row major  (element (i,j) at i*n + j)
 * tmp, x, y : vectors of length n
 *
 * Uses AVX (256-bit) packed double arithmetic; scalar SSE for the
 * 1..3 column tail and for the final alpha/beta combination.
 * ------------------------------------------------------------------ */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V AMD64 arguments:
               rdi  = n       (long)
               xmm0 = alpha   (double)
               xmm1 = beta    (double)
               rsi  = A       (const double *)
               rdx  = B       (const double *)
               rcx  = tmp     (double *)
               r8   = x       (const double *)
               r9   = y       (double *)
        */
        movq    %rdi, %rbx              /* n                       */
        movq    %rsi, %r12              /* A row pointer           */
        movq    %rdx, %r13              /* B row pointer           */
        movq    %rcx, %rbp              /* tmp                     */
        movq    %r8,  %r14              /* x                       */
        movq    %r9,  %r15              /* y                       */

        vmovapd %xmm0, %xmm13           /* alpha kept in xmm13     */
        vmovapd %xmm1, %xmm14           /* beta  kept in xmm14     */

        movq    %rbx, %r11
        shlq    $3, %r11                /* row stride in bytes     */
        movq    %rbx, %rsi
        andq    $-4, %rsi               /* n4 = n & ~3             */

        xorl    %edi, %edi              /* i = 0                   */

        .p2align 4
.Lrow:
        cmpq    %rbx, %rdi
        jge     .Lexit

        /* clear accumulators:
             A : ymm0, ymm1, ymm2        B : ymm3, ymm4, ymm5
             scalar tails: xmm11 (A x), xmm12 (B x)                */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %xmm11, %xmm11, %xmm11
        vxorpd  %xmm12, %xmm12, %xmm12

        xorl    %eax, %eax              /* j = 0                   */
        movq    %rsi, %rdx
        shrq    $2, %rdx                /* groups of 4 doubles     */
        testq   %rdx, %rdx
        jz      .Ltail

        /* peel a single group when the group count is odd */
        testb   $1, %dl
        jz      .Lpairs
        vmovupd (%r12,%rax,8), %ymm6
        vmovupd (%r13,%rax,8), %ymm7
        vmovupd (%r14,%rax,8), %ymm8
        vmulpd  %ymm8, %ymm6, %ymm9
        vmulpd  %ymm8, %ymm7, %ymm10
        vaddpd  %ymm9, %ymm0, %ymm0
        vaddpd  %ymm10, %ymm3, %ymm3
        addq    $4, %rax

        .p2align 4
.Lpairs:
        shrq    $1, %rdx                /* unrolled-by-2 counts    */
        jz      .Ltail

        .p2align 4
.Lvec:
        /* first 4 columns */
        vmovupd (%r12,%rax,8), %ymm6            /* A row j..j+3    */
        vmovupd (%r13,%rax,8), %ymm7            /* B row j..j+3    */
        vmovupd (%r14,%rax,8), %ymm8            /* x[j..j+3]       */
        vmulpd  %ymm8, %ymm6, %ymm9
        vmulpd  %ymm8, %ymm7, %ymm10
        vaddpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm10, %ymm4, %ymm4

        /* next 4 columns */
        vmovupd 32(%r12,%rax,8), %ymm6
        vmovupd 32(%r13,%rax,8), %ymm7
        vmovupd 32(%r14,%rax,8), %ymm8
        vmulpd  %ymm8, %ymm6, %ymm9
        vmulpd  %ymm8, %ymm7, %ymm10
        vaddpd  %ymm9, %ymm2, %ymm2
        vaddpd  %ymm10, %ymm5, %ymm5

        addq    $8, %rax
        decq    %rdx
        jnz     .Lvec

.Ltail:
        /* remaining 1..3 columns */
        movq    %rsi, %rax              /* j = n4                  */
        movq    %rbx, %rdx
        subq    %rsi, %rdx              /* tail count = n - n4     */
        jz      .Lsum
.Ltailloop:
        vmovsd  (%r12,%rax,8), %xmm6
        vmovsd  (%r13,%rax,8), %xmm7
        vmovsd  (%r14,%rax,8), %xmm8
        vmulsd  %xmm8, %xmm6, %xmm9
        vmulsd  %xmm8, %xmm7, %xmm10
        vaddsd  %xmm9, %xmm11, %xmm11
        vaddsd  %xmm10, %xmm12, %xmm12
        incq    %rax
        decq    %rdx
        jnz     .Ltailloop

.Lsum:
        /* add the partial accumulators together */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0            /* A partial sum   */
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm5, %ymm3, %ymm3            /* B partial sum   */

        /* horizontal reduction : ymm0 -> xmm6[0]  (A x) */
        vextractf128 $1, %ymm0, %xmm6
        vaddpd  %xmm0, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm11, %xmm6, %xmm6            /* + scalar tail   */

        /* horizontal reduction : ymm3 -> xmm7[0]  (B x) */
        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm3, %xmm7, %xmm7
        vunpckhpd %xmm7, %xmm7, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm12, %xmm7, %xmm7            /* + scalar tail   */

        /* y[i] = alpha * (A x)_i + beta * (B x)_i */
        vmulsd  %xmm13, %xmm6, %xmm8            /* alpha * Ax      */
        vmulsd  %xmm14, %xmm7, %xmm9            /* beta  * Bx      */
        vaddsd  %xmm9, %xmm8, %xmm9

        vmovsd  %xmm6, (%rbp,%rdi,8)            /* tmp[i] = Ax     */
        vmovsd  %xmm9, (%r15,%rdi,8)            /* y[i]            */

        /* next row */
        addq    %r11, %r12
        addq    %r11, %r13
        incq    %rdi
        jmp     .Lrow

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
