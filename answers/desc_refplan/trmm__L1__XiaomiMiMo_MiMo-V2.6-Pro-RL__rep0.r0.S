/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * A : m x m, row-major, unit *lower* triangular (only A[k][i], k > i, is used)
 * B : m x n, row-major, overwritten in place
 *
 * for i = 0 .. m-1:
 *     for j = 0 .. n-1:
 *        B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd %xmm0, %ymm0          /* ymm0 = alpha x 4 */

        movq    %rsi, %r12
        andq    $-4, %r12                  /* r12 = n & ~3 : vector part length */

        xorl    %r9d, %r9d                 /* i = 0 */
        movq    %rcx, %r8                  /* r8 = &B[i][0] */

.Lrow:
        /* ---- accumulate sum_{k=i+1..m-1} A[k][i] * B[k][*] into row i ---- */
        leaq    1(%r9), %r11               /* k = i+1 */
        cmpq    %rdi, %r11
        jge     .Lscale                    /* i == m-1 : nothing to add */

        movq    %r11, %rax
        imulq   %rdi, %rax                 /* k*m */
        addq    %r9, %rax                  /* k*m + i */
        leaq    (%rdx,%rax,8), %rax        /* rax = &A[k][i]          */
        leaq    (%r8,%rsi,8), %r10         /* r10 = &B[k][0] = r8+8*n */

.Lk:
        vbroadcastsd (%rax), %ymm2         /* ymm2 = A[k][i] x 4      */

        xorl    %ebx, %ebx                 /* j = 0 */
        testq   %r12, %r12
        jz      .Lksc
.Lkvec:
        vmovupd (%r8,%rbx,8),  %ymm3       /* B[i][j..j+3] */
        vmovupd (%r10,%rbx,8), %ymm4       /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lkvec

.Lksc:
        cmpq    %rsi, %rbx
        jge     .Lknext
.Lkscloop:
        vmovsd  (%r10,%rbx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3        /* A[k][i] * B[k][j]          */
        vaddsd  (%r8,%rbx,8), %xmm3, %xmm3 /* + B[i][j]                  */
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lkscloop

.Lknext:
        leaq    (%rax,%rdi,8), %rax        /* rax += 8*m : &A[k+1][i]   */
        leaq    (%r10,%rsi,8), %r10        /* r10 += 8*n : &B[k+1][0]   */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lk

        /* ---- scale row i by alpha ---- */
.Lscale:
        xorl    %ebx, %ebx                 /* j = 0 */
        testq   %r12, %r12
        jz      .Lspsc
.Lspvec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .Lspvec

.Lspsc:
        cmpq    %rsi, %rbx
        jge     .Lnext
.Lspscloop:
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lspscloop

        /* ---- next row ---- */
.Lnext:
        incq    %r9
        leaq    (%r8,%rsi,8), %r8          /* r8 += 8*n : &B[i+1][0] */
        cmpq    %rdi, %r9
        jl      .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
