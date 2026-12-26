/*
 * gemm.S -- x86-64 implementation of
 *
 *   void gemm(long ni, long nj, long nk,
 *             double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   for (i = 0; i < ni; i++) {
 *       for (j = 0; j < nj; j++)
 *           C[i][j] = beta * C[i][j];
 *       for (k = 0; k < nk; k++)
 *           for (j = 0; j < nj; j++)
 *               C[i][j] += alpha * A[i][k] * B[k][j];
 *   }
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512).  All memory accesses use
 * unaligned forms, so no alignment is required.  A separate multiply and
 * add are used so the per-element rounding matches the C code exactly.
 */
        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (,%rsi,8), %r10        /* r10 = nj*8, row stride of B and C   */
        leaq    (,%rdx,8), %r11        /* r11 = nk*8, row stride of A         */
        movq    %r10, %rbp
        andq    $-32, %rbp             /* rbp = (nj & ~3)*8, end of vec phase */

        vunpcklpd %xmm1, %xmm1, %xmm1  /* xmm1 = [beta, beta]                 */
        vbroadcastsd %xmm1, %ymm7      /* ymm7 = [beta, beta, beta, beta]     */

        xorl    %ebx, %ebx             /* rbx = i = 0                         */
        movq    %rcx, %r13             /* r13 = &C[i][0]                      */
        movq    %r8,  %r14             /* r14 = &A[i][0]                      */
        jmp     .L_i_test

.L_i_body:
        /* ---- phase S: C[i][j] *= beta for the whole row ---- */
        xorl    %eax, %eax             /* rax = byte offset j*8               */
.L_beta4:                              /* 4 doubles per iteration             */
        cmpq    %rbp, %rax
        jae     .L_beta_tail2
        vmovupd (%r13,%rax), %ymm4
        vmulpd  %ymm7, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax)
        addq    $32, %rax
        jmp     .L_beta4
.L_beta_tail2:                         /* 2 doubles iff (nj & 2)              */
        testb   $2, %sil
        je      .L_beta_tail1
        vmovupd (%r13,%rax), %xmm4
        vmulpd  %xmm1, %xmm4, %xmm4
        vmovupd %xmm4, (%r13,%rax)
        addq    $16, %rax
.L_beta_tail1:                         /* 1 double iff (nj & 1)               */
        testb   $1, %sil
        je      .L_beta_done
        vmovsd  (%r13,%rax), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax)
.L_beta_done:

        /* ---- k loop: C[i][:] += (alpha*A[i][k]) * B[k][:] ---- */
        xorl    %r12d, %r12d           /* r12 = k = 0                         */
        movq    %r9, %r15              /* r15 = &B[k][0]                      */
        jmp     .L_k_test
.L_k_body:
        vmovsd  (%r14,%r12,8), %xmm2   /* xmm2 = A[i][k]                      */
        vmulsd  %xmm0, %xmm2, %xmm2    /* xmm2 = A[i][k]*alpha (low lane)     */
        vunpcklpd %xmm2, %xmm2, %xmm2  /* xmm2 = [f, f]                       */
        vbroadcastsd %xmm2, %ymm6      /* ymm6 = [f, f, f, f]                 */

        xorl    %eax, %eax             /* rax = byte offset j*8               */
.L_acc4:                               /* 4 doubles per iteration             */
        cmpq    %rbp, %rax
        jae     .L_acc_tail2
        vmovupd (%r13,%rax), %ymm4     /* C chunk                             */
        vmovupd (%r15,%rax), %ymm5     /* B chunk                             */
        vmulpd  %ymm6, %ymm5, %ymm5    /* ymm5 = f * B chunk                  */
        vaddpd  %ymm5, %ymm4, %ymm4    /* ymm4 = C + f*B  (mul, then add)     */
        vmovupd %ymm4, (%r13,%rax)
        addq    $32, %rax
        jmp     .L_acc4
.L_acc_tail2:                          /* 2 doubles iff (nj & 2)              */
        testb   $2, %sil
        je      .L_acc_tail1
        vmovupd (%r13,%rax), %xmm4
        vmovupd (%r15,%rax), %xmm5
        vmulpd  %xmm2, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vmovupd %xmm4, (%r13,%rax)
        addq    $16, %rax
.L_acc_tail1:                          /* 1 double iff (nj & 1)               */
        testb   $1, %sil
        je      .L_k_next
        vmovsd  (%r13,%rax), %xmm4
        vmovsd  (%r15,%rax), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax)
.L_k_next:
        incq    %r12                   /* k++                                 */
        addq    %r10, %r15             /* &B[k+1][0]                          */
.L_k_test:
        cmpq    %rdx, %r12
        jb      .L_k_body

        addq    %r10, %r13             /* &C[i+1][0]                          */
        addq    %r11, %r14             /* &A[i+1][0]                          */
        incq    %rbx                   /* i++                                 */
.L_i_test:
        cmpq    %rdi, %rbx
        jb      .L_i_body

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
