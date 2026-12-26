/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Row-major:  A is ni x nk, B is nk x nj, C is ni x nj.
 *
 *   for i = 0..ni-1
 *       for j = 0..nj-1        C[i][j] = beta * C[i][j]
 *       for k = 0..nk-1
 *           for j = 0..nj-1    C[i][j] += (alpha * A[i][k]) * B[k][j]
 *
 * SysV AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * The product is formed exactly as the outline above prescribes:
 * (alpha * A[i][k]) is rounded once per (i,k), then multiplied by B[k][j]
 * and added to C[i][j] -- i.e. no reassociation, no fused multiply-add.
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- set up live values ------------------------------------- */
        movq    %rcx, %r12              /* r12 = &C[i][0]              */
        movq    %rdi, %rax              /* rax = rows left (i)         */
        movq    %rsi, %r13              /* r13 = nj                    */
        movq    %rdx, %r14              /* r14 = nk                    */
        movq    %r9,  %rbx              /* rbx = B base                */
        movq    %r8,  %r15              /* r15 = &A[i][0]              */

        movq    %r13, %r11
        shlq    $3,   %r11              /* r11 = row stride of C and B */
        movq    %r14, %r10
        shlq    $3,   %r10              /* r10 = row stride of A       */

        /* ymm2 = [beta beta beta beta]                              */
        vmovddup    %xmm1, %xmm2
        vinsertf128 $1, %xmm2, %ymm2, %ymm2

        testq   %rax, %rax
        jz      .Ldone

/*===================== row loop ======================*/
.Lrow:
        /* ---- C[i][:] *= beta ------------------------------------- */
        movq    %r12, %rcx
        movq    %r13, %rdx
        cmpq    $4,   %rdx
        jb      .Lbeta2

        .p2align 4
.Lbeta4:
        vmovupd (%rcx),   %ymm3
        vmulpd  %ymm2,    %ymm3, %ymm3
        vmovupd %ymm3,    (%rcx)
        addq    $32,      %rcx
        subq    $4,       %rdx
        cmpq    $4,       %rdx
        jae     .Lbeta4

.Lbeta2:
        cmpq    $2,       %rdx
        jb      .Lbeta1
        vmovupd (%rcx),   %xmm3
        vmulpd  %xmm2,    %xmm3, %xmm3
        vmovupd %xmm3,    (%rcx)
        addq    $16,      %rcx
        subq    $2,       %rdx

.Lbeta1:
        testq   %rdx,     %rdx
        jz      .Lbeta_done
.Lbeta1l:
        vmovsd  (%rcx),   %xmm3
        vmulsd  %xmm1,    %xmm3, %xmm3
        vmovsd  %xmm3,    (%rcx)
        addq    $8,       %rcx
        decq    %rdx
        jnz     .Lbeta1l

.Lbeta_done:
        /* ---- accumulate the products of the row ------------------- */
        movq    %r15, %rdi              /* A pointer for this row       */
        movq    %rbx, %r8               /* B row pointer               */
        movq    %r14, %rsi              /* k counter                   */

        .p2align 4
.Lk_loop:
        /* ak = alpha * A[i][k], broadcast to all four lanes          */
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm0,  %xmm3, %xmm3
        vmovddup %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

        movq    %r12, %rcx              /* C row walk                  */
        movq    %r8,  %r9               /* B row walk                  */
        movq    %r13, %rdx

        cmpq    $8,   %rdx
        jb      .Lj4

        .p2align 4
.Lj8:                                   /* 8 doubles per iteration      */
        vmovupd (%r9),    %ymm4
        vmulpd  %ymm3,    %ymm4, %ymm4
        vmovupd (%rcx),   %ymm5
        vaddpd  %ymm4,    %ymm5, %ymm5
        vmovupd %ymm5,    (%rcx)

        vmovupd 32(%r9),  %ymm4
        vmulpd  %ymm3,    %ymm4, %ymm4
        vmovupd 32(%rcx), %ymm5
        vaddpd  %ymm4,    %ymm5, %ymm5
        vmovupd %ymm5,    32(%rcx)

        addq    $64, %rcx
        addq    $64, %r9
        subq    $8,  %rdx
        cmpq    $8,  %rdx
        jae     .Lj8

.Lj4:                                   /* 4 doubles                    */
        cmpq    $4,   %rdx
        jb      .Lj2
        vmovupd (%r9),  %ymm4
        vmulpd  %ymm3,  %ymm4, %ymm4
        vmovupd (%rcx), %ymm5
        vaddpd  %ymm4,  %ymm5, %ymm5
        vmovupd %ymm5,  (%rcx)
        addq    $32, %rcx
        addq    $32, %r9
        subq    $4,  %rdx

.Lj2:                                   /* 2 doubles                    */
        cmpq    $2,   %rdx
        jb      .Lj1
        vmovupd (%r9),  %xmm4
        vmulpd  %xmm3,  %xmm4, %xmm4
        vmovupd (%rcx), %xmm5
        vaddpd  %xmm4,  %xmm5, %xmm5
        vmovupd %xmm5,  (%rcx)
        addq    $16, %rcx
        addq    $16, %r9
        subq    $2,  %rdx

.Lj1:                                   /* scalars                      */
        testq   %rdx, %rdx
        jz      .Ljdone
.Lj1l:
        vmovsd  (%r9),   %xmm4
        vmulsd  %xmm3,   %xmm4, %xmm4
        vaddsd  (%rcx),  %xmm4, %xmm4
        vmovsd  %xmm4,   (%rcx)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %rdx
        jnz     .Lj1l

.Ljdone:
        addq    $8,   %rdi              /* next A element              */
        addq    %r11, %r8               /* next B row                  */
        decq    %rsi
        jnz     .Lk_loop

        addq    %r11, %r12              /* next C row                  */
        addq    %r10, %r15              /* next A row                  */
        decq    %rax
        jnz     .Lrow

/*===================== epilogue ======================*/
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
