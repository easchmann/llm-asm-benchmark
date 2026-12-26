/*
 * trmm:   B <- alpha * tril_unit(A) * B        (B is overwritten in place)
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   A : m x m, row-major, unit lower triangular.
 *       Only the entries A[k][i] with k > i are referenced; everything
 *       else in A is ignored.
 *   B : m x n, row-major, input and output.
 *
 *   for i = 0 .. m-1
 *       for j = 0 .. n-1
 *           B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * The outer loop runs in increasing i, so when row i is formed, the rows
 * B[i+1..m-1] still hold their original values; only row i is written.
 *
 * System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
 *
 * SSE2/AVX/AVX2 only (no AVX-512), and nothing is called by this routine.
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = m                      */
        leaq    0(,%rsi,8), %r9         /* r9  = 8*n : row step of B    */
        leaq    0(,%rdi,8), %r10        /* r10 = 8*m : row step of A    */
        movq    %r8, %r14               /* r14 = &B[0][0]               */
        leaq    (%rcx,%r10), %r15       /* r15 = &A[1][0]               */

        vmovapd %xmm0, %xmm1            /* xmm1 = alpha (scalar)        */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha in all 4 lanes  */

        xorl    %r13d, %r13d            /* i = 0                        */

/* -------------------------------------------------------------------- *
 *  row i :   r14 -> &B[i][0]        r15 -> &A[i+1][i]
 * -------------------------------------------------------------------- */
.Li_loop:
        cmpq    %r12, %r13
        jge     .Ldone

        movq    %r14, %rbx              /* rbx = p    = &B[i][j]        */
        leaq    (%r14,%r9), %rax        /* rax = end of row i           */
        movq    %r12, %rbp
        subq    %r13, %rbp
        decq    %rbp                    /* rbp = kcnt = m - i - 1       */

/* ------------------------- 16 columns at a time ---------------------- */
.Lj16:
        movq    %rax, %rdx
        subq    %rbx, %rdx              /* bytes left in row i          */
        cmpq    $128, %rdx
        jb      .Lj8

        vmovupd (%rbx), %ymm2
        vmovupd 32(%rbx), %ymm3
        vmovupd 64(%rbx), %ymm4
        vmovupd 96(%rbx), %ymm5
        movq    %r15, %rcx              /* rcx = &A[i+1][i]             */
        leaq    (%rbx,%r9), %rsi        /* rsi = &B[i+1][j]             */
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lk16_done
.Lk16:
        vbroadcastsd (%rcx), %ymm6      /* ymm6 = A[k][i]               */
        vmulpd  (%rsi), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  32(%rsi), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  64(%rsi), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmulpd  96(%rsi), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    %r10, %rcx              /* next row of the A column     */
        addq    %r9, %rsi               /* next row of B                */
        decq    %rdx
        jnz     .Lk16
.Lk16_done:
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm5, %ymm5
        vmovupd %ymm2, (%rbx)
        vmovupd %ymm3, 32(%rbx)
        vmovupd %ymm4, 64(%rbx)
        vmovupd %ymm5, 96(%rbx)
        addq    $128, %rbx
        jmp     .Lj16

/* -------------------------- 8 columns at a time ---------------------- */
.Lj8:
        movq    %rax, %rdx
        subq    %rbx, %rdx
        cmpq    $64, %rdx
        jb      .Lj4

        vmovupd (%rbx), %ymm2
        vmovupd 32(%rbx), %ymm3
        movq    %r15, %rcx
        leaq    (%rbx,%r9), %rsi
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lk8_done
.Lk8:
        vbroadcastsd (%rcx), %ymm4
        vmulpd  (%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  32(%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %r10, %rcx
        addq    %r9, %rsi
        decq    %rdx
        jnz     .Lk8
.Lk8_done:
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm2, (%rbx)
        vmovupd %ymm3, 32(%rbx)
        addq    $64, %rbx
        jmp     .Lj8

/* -------------------------- 4 columns at a time ---------------------- */
.Lj4:
        movq    %rax, %rdx
        subq    %rbx, %rdx
        cmpq    $32, %rdx
        jb      .Lj1

        vmovupd (%rbx), %ymm2
        movq    %r15, %rcx
        leaq    (%rbx,%r9), %rsi
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lk4_done
.Lk4:
        vbroadcastsd (%rcx), %ymm4
        vmulpd  (%rsi), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    %r10, %rcx
        addq    %r9, %rsi
        decq    %rdx
        jnz     .Lk4
.Lk4_done:
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)
        addq    $32, %rbx
        jmp     .Lj4

/* ------------------------- remaining 0..3 columns -------------------- */
.Lj1:
        cmpq    %rax, %rbx
        jae     .Li_next

        vmovsd  (%rbx), %xmm2           /* acc = B[i][j]                */
        movq    %r15, %rcx
        leaq    (%rbx,%r9), %rsi
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lk1_done
.Lk1:
        vmovsd  (%rcx), %xmm3
        vmulsd  (%rsi), %xmm3, %xmm3    /* A[k][i] * B[k][j]            */
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    %r10, %rcx
        addq    %r9, %rsi
        decq    %rdx
        jnz     .Lk1
.Lk1_done:
        vmulsd  %xmm1, %xmm2, %xmm2     /* * alpha                      */
        vmovsd  %xmm2, (%rbx)
        addq    $8, %rbx
        jmp     .Lj1

/* ---------------------------- next row i ---------------------------- */
.Li_next:
        incq    %r13
        addq    %r9, %r14               /* &B[i+1][0]                   */
        leaq    8(%r15,%r10), %r15      /* &A[i+2][i+1] = old + 8m + 8  */
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
