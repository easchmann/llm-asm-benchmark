/*
 * gemm -- C = beta*C + alpha*A*B   (row-major, double precision)
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * System V ABI: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1,
 *               C=rcx, A=r8, B=r9
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx                       /* rbx is callee-saved        */

        vbroadcastsd %xmm1, %ymm5          /* ymm5 = beta beta beta beta */
        movq    %rsi, %rbx
        andq    $-4, %rbx                  /* rbx = nj & ~3 (end of vec) */

/* ------------------------- for i = 0 .. ni-1 ------------------------- */
.Lrow:

        /* -------- scale row i of C by beta -------- */
        xorl    %eax, %eax                 /* j = 0                      */
.Lscale_vec:
        cmpq    %rbx, %rax
        jge     .Lscale_scalar
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3        /* * beta                     */
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lscale_vec

.Lscale_scalar:
        cmpq    %rsi, %rax
        jge     .Lkinit
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lscale_scalar


        /* -------- accumulate sum_k alpha*A[i][k]*B[k][j] into row i ---- */
.Lkinit:
        xorl    %r11d, %r11d               /* k = 0                      */
        movq    %r9, %r10                  /* r10 = row k of B           */

.Lk:
        cmpq    %rdx, %r11
        jge     .Lrowend

        vmulsd  (%r8,%r11,8), %xmm0, %xmm2 /* s = alpha * A[i][k]        */
        vbroadcastsd %xmm2, %ymm2          /* ymm2 = s s s s             */

        xorl    %eax, %eax                 /* j = 0                      */
.Lacc_vec:
        cmpq    %rbx, %rax
        jge     .Lacc_scalar
        vmovupd (%r10,%rax,8), %ymm3       /* B[k][j..j+3]               */
        vmulpd  %ymm2, %ymm3, %ymm3        /* * s                        */
        vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lacc_vec

.Lacc_scalar:
        cmpq    %rsi, %rax
        jge     .Lknext
        vmulsd  (%r10,%rax,8), %xmm2, %xmm3 /* s * B[k][j] (xmm2 lane0=s)*/
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lacc_scalar

.Lknext:
        leaq    (%r10,%rsi,8), %r10        /* next row of B (8*nj)       */
        addq    $1, %r11                   /* ++k                        */
        jmp     .Lk


        /* -------- next row of C and A ------------------------------- */
.Lrowend:
        leaq    (%rcx,%rsi,8), %rcx        /* C row advance (8*nj)       */
        leaq    (%r8,%rdx,8), %r8          /* A row advance (8*nk)       */
        subq    $1, %rdi                   /* --i                        */
        jnz     .Lrow


        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
