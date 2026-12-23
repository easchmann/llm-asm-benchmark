/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Computes (row-major storage, C is input and output):
 *
 *      for (i) {
 *          for (j) C[i*nj+j] *= beta;
 *          for (k) for (j) C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j];
 *      }
 *
 * System V AMD64 ABI arguments
 *      rdi = ni   rsi = nj   rdx = nk
 *      xmm0 = alpha   xmm1 = beta
 *      r8 = C   r9 = A   8(%rsp) = B  ->  16(%rbp) after the prologue
 *
 * Implementation
 *      ymm0 = alpha broadcast, ymm1 = beta broadcast.
 *      main loop: blocks of 16 columns, 1 row at a time.
 *          accumulator is seeded with beta*C, then the k loop adds
 *          (alpha*A[i][k]) * B[k][j..] in exactly the order the C source
 *          would (vmulpd for alpha*A, vmulpd for the product, vaddpd for
 *          the accumulation) - no FMA is used, so rounding matches the
 *          scalar reference bitwise (as long as it is not compiled with
 *          fused multiply-add contraction).
 *      the remaining (nj % 16) columns are handled by a scalar kernel that
 *      follows the very same arithmetic order.
 *
 * Registers
 *      r12 = ni, r13 = nj, r14 = nk, r8 = C, r9 = A, r15 = B
 *      ymm0 = alpha, ymm1 = beta : preserved
 *      everything else is scratch
 *
 * No external calls, SSE2/AVX only (no AVX-512).
 */

        .text
        .p2align 4,,15
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = ni                       */
        movq    %rsi, %r13              /* r13 = nj                       */
        movq    %rdx, %r14              /* r14 = nk                       */
        /* r8 = C , r9 = A */
        movq    16(%rbp), %r15          /* r15 = B                        */

        testq   %r12, %r12              /* ni == 0: nothing to do         */
        jz      .Lret

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha                   */
        vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta                    */

        /* wide part: nj & ~16 columns, in bytes */
        movq    %r13, %rax
        andq    $-16, %rax
        shlq    $3, %rax                /* rax = (nj & ~15) * 8           */
        movq    %rax, %r11              /* r11 = first scalar column      */

        testq   %rax, %rax
        jz      .Ltail

        xorq    %rbx, %rbx              /* rbx = column block byte offset */
        .p2align 4
.Lcol_loop:
        movq    %r8, %rcx               /* C row pointer (row i)          */
        movq    %r9, %rdx               /* A row pointer (row i)          */
        movq    %r12, %r10              /* rows left                      */
        .p2align 4
.Lrow_loop:
        /* acc = beta * C[i][jb .. jb+15]   (4 x 256 bit accumulators) */
        vmovupd (%rcx,%rbx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd 32(%rcx,%rbx), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd 64(%rcx,%rbx), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd 96(%rcx,%rbx), %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5

        leaq    (%r15,%rbx), %rsi       /* B pointer for this column block */
        movq    %r14, %rdi              /* k counter                      */
        testq   %rdi, %rdi
        jz      .Lrow_store
        .p2align 4
.Lk_loop:
        vbroadcastsd (%rdx), %ymm6      /* A[i][k]                        */
        vmulpd  %ymm0, %ymm6, %ymm6     /* alpha * A[i][k]                */
        vmovupd (%rsi), %ymm7           /* B[k][jb .. jb+3]               */
        vmovupd 32(%rsi), %ymm8         /* B[k][jb+4 .. jb+7]             */
        vmovupd 64(%rsi), %ymm9         /* B[k][jb+8 .. jb+11]            */
        vmovupd 96(%rsi), %ymm10        /* B[k][jb+12 .. jb+15]           */
        vmulpd  %ymm7, %ymm6, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm6, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmulpd  %ymm9, %ymm6, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm6, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        addq    $8, %rdx                /* next k: A (stride nk)          */
        leaq    (%rsi,%r13,8), %rsi     /* next k: B (stride nj)          */
        decq    %rdi
        jnz     .Lk_loop

.Lrow_store:
        vmovupd %ymm2, (%rcx,%rbx)
        vmovupd %ymm3, 32(%rcx,%rbx)
        vmovupd %ymm4, 64(%rcx,%rbx)
        vmovupd %ymm5, 96(%rcx,%rbx)

        leaq    (%rcx,%r13,8), %rcx     /* next row of C                  */
        /* %rdx already points at the next row of A after the k loop      */
        decq    %r10
        jnz     .Lrow_loop

        addq    $128, %rbx
        cmpq    %rax, %rbx
        jb      .Lcol_loop

        /* --- scalar kernel for the last (nj & 15) columns ------------ */
.Ltail:
        movq    %r13, %rax
        shlq    $3, %rax                /* rax = nj*8 = row stride in bytes */
        movq    %r8, %rcx               /* C row pointer                    */
        movq    %r12, %r10              /* rows left                        */
.Ltail_row:
        movq    %r11, %rsi              /* column byte offset               */
.Ltail_col:
        cmpq    %rax, %rsi
        jae     .Ltail_row_next
        leaq    (%r15,%rsi), %rbx       /* B + j                            */
        movq    %r9, %rdx               /* A row base                       */
        movq    %r14, %rdi              /* k counter                        */
        vmovsd  (%rcx,%rsi), %xmm2      /* C[i][j]                          */
        vmulsd  %xmm1, %xmm2, %xmm2     /* *= beta                          */
        testq   %rdi, %rdi
        jz      .Ltail_col_store
.Ltail_k:
        vmovsd  (%rdx), %xmm3           /* A[i][k]                          */
        vmulsd  %xmm0, %xmm3, %xmm3     /* alpha * A[i][k]                  */
        vmulsd  (%rbx), %xmm3, %xmm3    /* * B[k][j]                        */
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rdx                /* next k: A                        */
        leaq    (%rbx,%r13,8), %rbx     /* next k: B                        */
        decq    %rdi
        jnz     .Ltail_k
.Ltail_col_store:
        vmovsd  %xmm2, (%rcx,%rsi)
        addq    $8, %rsi
        jmp     .Ltail_col
.Ltail_row_next:
        leaq    (%rcx,%r13,8), %rcx     /* next row of C                    */
        leaq    (%r9,%r14,8), %r9       /* next row of A                    */
        decq    %r10
        jnz     .Ltail_row

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
