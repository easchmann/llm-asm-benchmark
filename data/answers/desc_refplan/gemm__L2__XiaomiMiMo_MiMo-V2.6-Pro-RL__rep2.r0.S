/*
 * gemm(ni, nj, nk, alpha, beta, C, A, B)
 *     C = alpha * A * B + beta * C
 *
 * A : ni x nk, B : nk x nj, C : ni x nj, all row-major (double).
 *
 * System V AMD64:  ni = %rdi, nj = %rsi, nk = %rdx,
 *                  alpha = %xmm0, beta = %xmm1,
 *                  C = %rcx, A = %r8, B = %r9
 *
 * Register usage inside the loops:
 *   %rdi  rows of C still to do
 *   %rsi  8*nj  -> byte stride of a row of C and of B, also row byte length
 *   %rdx  nk
 *   %rcx  current row of C
 *   %r8   current row of A
 *   %r9   base of B (constant)
 *   %r10  current row of B (walks with k)
 *   %r11  k index
 *   %rax  byte offset of the current column inside a row
 *   %rbx  8*nj & -32 : end of the 4-double (ymm) vector part of a row
 *   %r12  %rbx & -64 : end of the 8-double (2 x ymm) part of a row
 *   %xmm0 alpha, %xmm1 beta (never touched)
 *   %ymm5 beta broadcast, %ymm2 = alpha*A[i][k] broadcast, %ymm3/%ymm4 temps
 *
 * Fixes w.r.t. the plan:  the row stride is kept as a byte length (8*nj) so
 * that the column limit and the pointer advances can be derived from it alone;
 * %r12 (callee saved) is used for the 8-wide vector limit; %rdx keeps nk for
 * the A row advance and %r9 keeps the base of B.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12

        shlq    $3, %rsi                /* rsi = 8*nj                      */
        movq    %rsi, %rbx
        andq    $-32, %rbx              /* rbx  = end of ymm part          */
        movq    %rbx, %r12
        andq    $-64, %r12              /* r12  = end of 2*ymm part        */

        vbroadcastsd %xmm1, %ymm5       /* ymm5 = (beta,beta,beta,beta)    */

        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ---------- C[i][:] *= beta ------------------------------- */
        xorq    %rax, %rax
.Lbeta2:
        cmpq    %r12, %rax
        jae     .Lbeta1
        vmovupd (%rcx,%rax,1), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,1)
        vmovupd 32(%rcx,%rax,1), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rcx,%rax,1)
        addq    $64, %rax
        jmp     .Lbeta2
.Lbeta1:
        cmpq    %rbx, %rax
        jae     .Lbeta_scal
        vmovupd (%rcx,%rax,1), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,1)
        addq    $32, %rax
.Lbeta_scal:
        cmpq    %rsi, %rax
        jae     .Lacc_init
.Lbeta_scal_loop:
        movsd   (%rcx,%rax,1), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, (%rcx,%rax,1)
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .Lbeta_scal_loop

        /* ---------- C[i][j] += sum_k (alpha*A[i][k]) * B[k][j] ----- */
.Lacc_init:
        xorq    %r11, %r11              /* k = 0                        */
        movq    %r9, %r10               /* r10 = &B[0][0]               */
        .p2align 4
.Lk:
        cmpq    %rdx, %r11
        jae     .Lk_end

        movsd   (%r8,%r11,8), %xmm2     /* A[i][k]                      */
        mulsd   %xmm0, %xmm2            /* s = alpha * A[i][k]          */
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
.Lacc2:
        cmpq    %r12, %rax
        jae     .Lacc1
        vmovupd (%rcx,%rax,1), %ymm3
        vmovupd (%r10,%rax,1), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%rcx,%rax,1)
        vmovupd 32(%rcx,%rax,1), %ymm3
        vmovupd 32(%r10,%rax,1), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, 32(%rcx,%rax,1)
        addq    $64, %rax
        jmp     .Lacc2
.Lacc1:
        cmpq    %rbx, %rax
        jae     .Lacc_scal
        vmovupd (%rcx,%rax,1), %ymm3
        vmovupd (%r10,%rax,1), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%rcx,%rax,1)
        addq    $32, %rax
.Lacc_scal:
        cmpq    %rsi, %rax
        jae     .Lk_next
.Lacc_scal_loop:
        movsd   (%rcx,%rax,1), %xmm3
        movsd   (%r10,%rax,1), %xmm4
        mulsd   %xmm2, %xmm4            /* xmm2 lane 0 == s             */
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%rcx,%rax,1)
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .Lacc_scal_loop

.Lk_next:
        addq    %rsi, %r10              /* next row of B                */
        incq    %r11
        jmp     .Lk
.Lk_end:

        addq    %rsi, %rcx              /* next row of C                */
        leaq    (%r8,%rdx,8), %r8       /* next row of A  (+ 8*nk)      */
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
