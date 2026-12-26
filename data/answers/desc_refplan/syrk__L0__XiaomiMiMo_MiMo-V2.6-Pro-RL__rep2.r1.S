/*  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C: n x n (row-major), A: n x m (row-major).
 *  Only the lower triangle of C (j <= i) is updated:
 *      C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k];
 *
 *  Registers (System V):
 *    rdi = n, rsi = m, rdx = C (then i), rcx = A,
 *    xmm0 = alpha, xmm1 = beta
 *    rbx  = 4*floor(m/4)   (callee-saved)
 *    r9   = pointer to row i of C
 *    r8   = pointer to row i of A
 *    r10  = pointer to row j of A
 *    r11  = j, rax = k
 *    ymm2 = 4-lane dot accumulator, xmm5 = scalar-tail accumulator
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx                    /* callee-saved */

        /* rbx = 4 * floor(m/4): number of k covered by the vector loop */
        movq    %rsi, %rbx
        andq    $-4, %rbx

        movq    %rdx, %r9               /* r9 = pointer to row i of C   */
        movq    %rcx, %r8               /* r8 = pointer to row i of A   */
        xorq    %rdx, %rdx              /* i = 0 (C base no longer needed) */

        .p2align 4
.Lrow:
        movq    %rcx, %r10              /* r10 = pointer to row j of A */
        xorq    %r11, %r11              /* j = 0 */

        .p2align 4
.Lcol:
        cmpq    %rdx, %r11              /* j <= i ? */
        ja      .Lrow_end               /* j > i -> next row */

        /* ---- d = sum_k A[i][k] * A[j][k], both rows contiguous ---- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* 4-lane vector accumulator   */
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar tail accumulator     */
        xorq    %rax, %rax              /* k = 0 */

        cmpq    %rbx, %rax
        jae     .Lvec_end

        .p2align 4
.Lvec:
        vmovupd (%r8,%rax,8), %ymm3     /* A[i][k..k+3] (unaligned) */
        vmovupd (%r10,%rax,8), %ymm4    /* A[j][k..k+3] (unaligned) */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lvec

.Lvec_end:
        cmpq    %rsi, %rax              /* scalar tail: k = rbx .. m-1 */
        jae     .Lreduce

        .p2align 4
.Ltail:
        vmovsd  (%r8,%rax,8), %xmm3
        vmovsd  (%r10,%rax,8), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5     /* keep lane 0 of ymm2 intact  */
        addq    $1, %rax
        cmpq    %rsi, %rax
        jb      .Ltail

        vaddsd  %xmm5, %xmm2, %xmm2     /* fold tail into lane 0 */

.Lreduce:
        /* horizontal sum of the four doubles in ymm2 */
        vextractf128 $1, %ymm2, %xmm3   /* xmm3 = [a2 a3]        */
        vaddpd  %xmm3, %xmm2, %xmm2     /* xmm2 = [a0+a2, a1+a3] */
        vpermilpd $1, %xmm2, %xmm3      /* xmm3 = [a1+a3, a0+a2] */
        vaddsd  %xmm3, %xmm2, %xmm2     /* xmm2 = d              */

        /* C[i][j] = beta * C[i][j] + alpha * d */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * d             */
        vmovsd  (%r9,%r11,8), %xmm3     /* C[i][j]               */
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta * C[i][j]        */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        /* next j: advance the row-j pointer of A by one row */
        leaq    (%r10,%rsi,8), %r10
        addq    $1, %r11
        jmp     .Lcol

.Lrow_end:
        /* next i: advance C row by one row and A row i by one row */
        leaq    (%r9,%rdi,8), %r9
        leaq    (%r8,%rsi,8), %r8
        addq    $1, %rdx
        cmpq    %rdi, %rdx
        jb      .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
