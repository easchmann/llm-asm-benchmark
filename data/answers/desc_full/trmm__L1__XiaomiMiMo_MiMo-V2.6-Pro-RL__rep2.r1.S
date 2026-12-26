/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64 ABI:
 *      rdi  = m           (integer arg #1)
 *      rsi  = n           (integer arg #2)
 *      xmm0 = alpha       (FP args use the xmm registers only)
 *      rdx  = A           (integer arg #3)
 *      rcx  = B           (integer arg #4)
 *
 * Algorithm:
 *   for i = 0 .. m-1
 *       for j = 0 .. n-1
 *           B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
 *
 * Rows of B are processed from top to bottom; when row i is built, rows
 * k > i still hold their original values, which is exactly what is needed.
 *
 * A is m x m row-major:  A[k][i] lives at A + 8*(k*m + i).
 *   -> &A[i+1][i] = A + 8*(i*(m+1) + m)      (start of the row scan)
 *   -> + 8*m per step in k                    (down a column of A)
 *   -> + 8*(m+1) when i is incremented
 * B is m x n row-major:  row step = 8*n.
 *
 * SSE2/AVX/AVX2 only; nothing is called.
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

        movq    %rdi, %r12              /* r12 = m                    */
        movq    %rsi, %r13              /* r13 = n                    */

        vmovapd %xmm0, %xmm9            /* xmm9 = alpha (scalar)      */
        vbroadcastsd %xmm0, %ymm8       /* ymm8 = alpha in 4 lanes    */

        leaq    (,%rsi,8), %rbp         /* rbp = 8*n : row step of B  */
        leaq    (,%rdi,8), %r14         /* r14 = 8*m : row step of A  */

        movq    %rcx, %rbx              /* rbx = &B[0][0]             */
        leaq    (%rdx,%r14), %r15       /* r15 = &A[i+1][i], i = 0    */

        xorl    %r11d, %r11d            /* r11 = i = 0                */

/* --------------------------------------------------------------------- *
 *  row i :  rbx -> &B[i][0]        r15 -> &A[i+1][i]
 *           rax -> &B[i][n]        r10 = number of k steps (m-i-1)
 * --------------------------------------------------------------------- */
.Lrow:
        cmpq    %r12, %r11
        jge     .Ldone

        movq    %r12, %r10              /* r10 = m - i - 1            */
        subq    %r11, %r10
        decq    %r10

        leaq    (%rbx,%rbp), %rax       /* rax = end of current row   */

/* ---------------------------- 16 columns ------------------------------ */
.Lj16:
        movq    %rax, %rdx
        subq    %rbx, %rdx              /* bytes left in the row      */
        cmpq    $128, %rdx
        jb      .Lj8

        vmovupd (%rbx), %ymm1
        vmovupd 32(%rbx), %ymm2
        vmovupd 64(%rbx), %ymm3
        vmovupd 96(%rbx), %ymm4

        movq    %r15, %rdx              /* a = &A[i+1][i]             */
        leaq    (%rbx,%rbp), %rsi       /* b = &B[i+1][j]             */
        movq    %r10, %rdi              /* k counter                  */
        testq   %rdi, %rdi
        jz      .Lk16_done
.Lk16:
        vbroadcastsd (%rdx), %ymm0
        vmulpd  (%rsi), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  64(%rsi), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        vmulpd  96(%rsi), %ymm0, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    %r14, %rdx              /* next row of column i of A  */
        addq    %rbp, %rsi              /* next row of B              */
        decq    %rdi
        jnz     .Lk16
.Lk16_done:
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm4, %ymm4
        vmovupd %ymm1, (%rbx)
        vmovupd %ymm2, 32(%rbx)
        vmovupd %ymm3, 64(%rbx)
        vmovupd %ymm4, 96(%rbx)
        addq    $128, %rbx
        jmp     .Lj16

/* ----------------------------- 8 columns ------------------------------ */
.Lj8:
        movq    %rax, %rdx
        subq    %rbx, %rdx
        cmpq    $64, %rdx
        jb      .Lj4

        vmovupd (%rbx), %ymm1
        vmovupd 32(%rbx), %ymm2

        movq    %r15, %rdx
        leaq    (%rbx,%rbp), %rsi
        movq    %r10, %rdi
        testq   %rdi, %rdi
        jz      .Lk8_done
.Lk8:
        vbroadcastsd (%rdx), %ymm0
        vmulpd  (%rsi), %ymm0, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    %r14, %rdx
        addq    %rbp, %rsi
        decq    %rdi
        jnz     .Lk8
.Lk8_done:
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm2, %ymm2
        vmovupd %ymm1, (%rbx)
        vmovupd %ymm2, 32(%rbx)
        addq    $64, %rbx
        jmp     .Lj8

/* ----------------------------- 4 columns ------------------------------ */
.Lj4:
        movq    %rax, %rdx
        subq    %rbx, %rdx
        cmpq    $32, %rdx
        jb      .Lj1

        vmovupd (%rbx), %ymm1

        movq    %r15, %rdx
        leaq    (%rbx,%rbp), %rsi
        movq    %r10, %rdi
        testq   %rdi, %rdi
        jz      .Lk4_done
.Lk4:
        vbroadcastsd (%rdx), %ymm0
        vmulpd  (%rsi), %ymm0, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    %r14, %rdx
        addq    %rbp, %rsi
        decq    %rdi
        jnz     .Lk4
.Lk4_done:
        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%rbx)
        addq    $32, %rbx
        jmp     .Lj4

/* ---------------------- remaining 0..3 columns ------------------------ */
.Lj1:
        cmpq    %rax, %rbx
        jae     .Lnextr

        vmovsd  (%rbx), %xmm1           /* acc = B[i][j]              */
        movq    %r15, %rdx
        leaq    (%rbx,%rbp), %rsi
        movq    %r10, %rdi
        testq   %rdi, %rdi
        jz      .Lk1_done
.Lk1:
        vmovsd  (%rdx), %xmm0           /* A[k][i]                    */
        vmulsd  (%rsi), %xmm0, %xmm0    /* A[k][i] * B[k][j]          */
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    %r14, %rdx
        addq    %rbp, %rsi
        decq    %rdi
        jnz     .Lk1
.Lk1_done:
        vmulsd  %xmm9, %xmm1, %xmm1     /* * alpha                    */
        vmovsd  %xmm1, (%rbx)
        addq    $8, %rbx
        jmp     .Lj1

/* ----------------------------- next row ------------------------------- */
.Lnextr:
        incq    %r11
        addq    %rbp, %rbx              /* &B[i+1][0]                 */
        leaq    8(%r15,%r14), %r15      /* &A[i+2][i+1]               */
        jmp     .Lrow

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
