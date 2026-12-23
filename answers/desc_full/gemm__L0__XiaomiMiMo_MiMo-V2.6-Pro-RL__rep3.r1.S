/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 *   A : ni x nk,  B : nk x nj,  C : ni x nj   (row-major, C is input+output)
 *
 *   for (i = 0; i < ni; i++) {
 *       for (j = 0; j < nj; j++) C[i*nj+j] *= beta;
 *       for (k = 0; k < nk; k++)
 *           for (j = 0; j < nj; j++)
 *               C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j];
 *   }
 *
 * System V AMD64 ABI.  Integer-class args are numbered separately from the
 * SSE ones, therefore all six long/pointer args go in integer registers and
 * nothing is passed on the stack:
 *
 *      rdi = ni,   rsi = nj,   rdx = nk
 *      xmm0 = alpha,  xmm1 = beta
 *      rcx = C,   r8 = A,   r9 = B
 *
 * Register allocation
 *      rbx = C row pointer        rbp = B base
 *      r12 = i counter (ni)       r13 = nk
 *      r15 = A row pointer
 *      r14 = (nj & ~7) * 8        r10 = (nj & ~3) * 8
 *      r11 = nj * 8   (row stride in bytes)
 *      ymm0 = alpha broadcast,  ymm1 = beta broadcast
 *      all remaining registers are scratch; no function is called.
 *
 * The floating point operations are issued in exactly the order of the C
 * code (two separate multiplies and an add, no fused multiply-add), so the
 * results are bitwise equal to the scalar reference.
 */

        .text
        .p2align 4,,15
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %rbx              /* rbx = C                        */
        movq    %r8,  %r15              /* r15 = A                        */
        movq    %r9,  %rbp              /* rbp = B                        */
        movq    %rdi, %r12              /* r12 = ni (row counter)         */
        movq    %rdx, %r13              /* r13 = nk                       */

        movq    %rsi, %r14
        andq    $-8, %r14
        shlq    $3, %r14                /* r14 = (nj & ~7)*8              */
        movq    %rsi, %r10
        andq    $-4, %r10
        shlq    $3, %r10                /* r10 = (nj & ~3)*8              */
        movq    %rsi, %r11
        shlq    $3, %r11                /* r11 = nj*8  (row stride)       */

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha                   */
        vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta                    */

        .p2align 4
.Lrow:
        /* ---------- C[i][0..nj) *= beta ---------- */
        xorl    %edx, %edx
        .p2align 4
.Lscale8:
        cmpq    %r14, %rdx
        jae     .Lscale4
        vmovupd (%rbx,%rdx), %ymm2
        vmovupd 32(%rbx,%rdx), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2, (%rbx,%rdx)
        vmovupd %ymm3, 32(%rbx,%rdx)
        addq    $64, %rdx
        jmp     .Lscale8

        .p2align 4
.Lscale4:
        cmpq    %r10, %rdx
        jae     .Lscale1
        vmovupd (%rbx,%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rdx)
        addq    $32, %rdx
        jmp     .Lscale4

        .p2align 4
.Lscale1:
        cmpq    %r11, %rdx
        jae     .Lscale_done
        vmovsd  (%rbx,%rdx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%rdx)
        addq    $8, %rdx
        jmp     .Lscale1
.Lscale_done:

        /* ---------- accumulate alpha*A[i][k]*B[k][*] over k ---------- */
        movq    %r15, %r8               /* scan over A[i][k]              */
        movq    %rbp, %rsi              /* scan over B[k][*]              */
        movq    %r13, %rdi              /* k counter                      */
        testq   %rdi, %rdi
        jz      .Lrow_next

        .p2align 4
.Lk:
        vbroadcastsd (%r8), %ymm4       /* A[i][k]                        */
        vmulpd  %ymm0, %ymm4, %ymm4     /* alpha * A[i][k]                */

        xorl    %edx, %edx
        .p2align 4
.Lk8:
        cmpq    %r14, %rdx
        jae     .Lk4
        vmovupd (%rbx,%rdx), %ymm2
        vmovupd 32(%rbx,%rdx), %ymm3
        vmovupd (%rsi,%rdx), %ymm5
        vmovupd 32(%rsi,%rdx), %ymm6
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        vmovupd %ymm2, (%rbx,%rdx)
        vmovupd %ymm3, 32(%rbx,%rdx)
        addq    $64, %rdx
        jmp     .Lk8

        .p2align 4
.Lk4:
        cmpq    %r10, %rdx
        jae     .Lk1
        vmovupd (%rbx,%rdx), %ymm2
        vmovupd (%rsi,%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rdx)
        addq    $32, %rdx
        jmp     .Lk4

        .p2align 4
.Lk1:
        cmpq    %r11, %rdx
        jae     .Lk_row_done
        vmovsd  (%rbx,%rdx), %xmm2
        vmovsd  (%rsi,%rdx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%rdx)
        addq    $8, %rdx
        jmp     .Lk1

.Lk_row_done:
        addq    %r11, %rsi              /* next row of B                  */
        addq    $8, %r8                 /* next element of A              */
        decq    %rdi
        jnz     .Lk

.Lrow_next:
        addq    %r11, %rbx              /* next row of C                  */
        leaq    (%r15,%r13,8), %r15     /* next row of A                  */
        decq    %r12
        jnz     .Lrow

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
