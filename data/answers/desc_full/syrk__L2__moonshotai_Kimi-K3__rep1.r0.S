/* syrk:  C = alpha*A*A^T + beta*C on the lower triangle of C.
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 calling convention:
 *   n     = %rdi
 *   m     = %rsi
 *   alpha = %xmm0
 *   beta  = %xmm1
 *   C     = %rdx
 *   A     = %rcx
 *
 * Only C[i][j] with j <= i is updated.  C and A are row-major.
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Precompute strides and vector-loop limits */
        movq    %rsi, %rbx
        andq    $-4, %rbx        /* rbx = m & ~3  (limit for 4-wide step) */
        movq    %rsi, %r10
        andq    $-8, %r10        /* r10 = m & ~7  (limit for 8-wide step) */
        movq    %rsi, %r15
        shlq    $3, %r15         /* r15 = m*8  (A row stride in bytes)    */
        movq    %rdi, %r11
        shlq    $3, %r11         /* r11 = n*8  (C row stride in bytes)    */

        xorl    %r8d, %r8d       /* i = 0                                 */
        movq    %rdx, %r12       /* r12 = &C[i][0]                        */
        movq    %rcx, %r13       /* r13 = &A[i][0]                        */

        testq   %rdi, %rdi
        jle     .Ldone           /* nothing to do if n <= 0              */

.Li_loop:
        xorl    %r9d, %r9d       /* j = 0                                 */
        movq    %rcx, %r14       /* r14 = &A[j][0], restart at row 0      */

.Lj_loop:
        /* dot = sum_k A[i][k] * A[j][k],  k = 0 .. m-1 */
        xorl    %eax, %eax       /* k = 0                                 */
        vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator, elements 0-3       */
        vxorpd  %ymm3, %ymm3, %ymm3   /* accumulator, elements 4-7       */

.Lk_loop8:
        cmpq    %r10, %rax
        jae     .Lk_try4
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd (%r14,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 32(%r13,%rax,8), %ymm4
        vmovupd 32(%r14,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $8, %rax
        jmp     .Lk_loop8

.Lk_try4:
        cmpq    %rbx, %rax
        jae     .Lk_hsum
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd (%r14,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $4, %rax

.Lk_hsum:
        /* reduce the 8 lane sums to one scalar in %xmm2[63:0] */
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

.Lk_tail:
        cmpq    %rsi, %rax
        jae     .Lk_done
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r14,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        incq    %rax
        jmp     .Lk_tail

.Lk_done:
        /* C[i][j] = alpha*dot + beta*C[i][j] */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * dot        */
        vmovsd  (%r12,%r9,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     /* beta * C[i][j]     */
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%r9,8)

        incq    %r9
        addq    %r15, %r14              /* advance A to row j+1 */
        cmpq    %r8, %r9
        jbe     .Lj_loop                /* while j <= i         */

        incq    %r8
        addq    %r15, %r13              /* advance A row i      */
        addq    %r11, %r12              /* advance C row i      */
        cmpq    %rdi, %r8
        jb      .Li_loop                /* while i < n          */

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
