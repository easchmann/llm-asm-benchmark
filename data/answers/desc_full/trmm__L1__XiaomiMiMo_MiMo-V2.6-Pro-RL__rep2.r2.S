/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64 calling convention
 *      rdi  = m
 *      rsi  = n
 *      xmm0 = alpha
 *      rdx  = A     (m x m, row major, unit lower triangular)
 *      rcx  = B     (m x n, row major, input + output)
 *
 * for i = 0 .. m-1
 *     for j = 0 .. n-1
 *         B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * Register allocation
 *      r12 = m
 *      r14 = 8*m   (stride between consecutive rows of A)
 *      rbp = 8*n   (stride between consecutive rows of B)
 *      rbx = pointer to the element B[i][j] currently being computed
 *      rax = one past the end of row i of B
 *      r15 = &A[i+1][i]
 *      r11 = i
 *      r10 = number of remaining k values = m-i-1
 *      ymm8 = alpha broadcast to 4 lanes, xmm9 = scalar alpha
 *      rdx, rsi, rdi are scratch inside the column loops
 *
 * NOTE: rows of B are contiguous, so when the whole row i has been
 * processed rbx already points at the start of row i+1
 * ( &B[i][n] == &B[i+1][0] ).  No second row advance may be performed.
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = m                      */
        leaq    (,%rdi,8), %r14         /* r14 = 8*m  (A row stride)    */
        leaq    (,%rsi,8), %rbp         /* rbp = 8*n  (B row stride)    */

        vmovapd %xmm0, %xmm9            /* xmm9 = alpha (scalar)        */
        vbroadcastsd %xmm0, %ymm8       /* ymm8 = alpha in 4 lanes      */

        movq    %rcx, %rbx              /* rbx = &B[0][0]               */
        leaq    (%rdx,%r14), %r15       /* r15 = &A[1][0] = &A[i+1][i]  */
        xorl    %r11d, %r11d            /* r11 = i = 0                  */

/* --------------------------------------------------------------------- *
 *  row i :  rbx -> current element of row i
 *           r15 -> &A[i+1][i]     r10 = m-i-1
 * --------------------------------------------------------------------- */
.Lrow:
        cmpq    %r12, %r11
        jge     .Ldone

        movq    %r12, %r10              /* r10 = m - i - 1              */
        subq    %r11, %r10
        decq    %r10

        leaq    (%rbx,%rbp), %rax       /* rax = end of current row     */

/* --------------------------- 16 columns ------------------------------- */
.Lj16:
        movq    %rax, %rdx
        subq    %rbx, %rdx              /* bytes left in the row        */
        cmpq    $128, %rdx
        jb      .Lj8

        vmovupd (%rbx), %ymm1
        vmovupd 32(%rbx), %ymm2
        vmovupd 64(%rbx), %ymm3
        vmovupd 96(%rbx), %ymm4

        movq    %r15, %rdx              /* a = &A[i+1][i]               */
        leaq    (%rbx,%rbp), %rsi       /* b = &B[i+1][j]               */
        movq    %r10, %rdi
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
        addq    %r14, %rdx              /* next row of column i of A    */
        addq    %rbp, %rsi              /* next row of B                */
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

/* ---------------------------- 8 columns ------------------------------- */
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

/* ---------------------------- 4 columns ------------------------------- */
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

        vmovsd  (%rbx), %xmm1           /* acc = B[i][j]                */
        movq    %r15, %rdx
        leaq    (%rbx,%rbp), %rsi
        movq    %r10, %rdi
        testq   %rdi, %rdi
        jz      .Lk1_done
.Lk1:
        vmovsd  (%rdx), %xmm0           /* A[k][i]                      */
        vmulsd  (%rsi), %xmm0, %xmm0    /* A[k][i] * B[k][j]            */
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    %r14, %rdx
        addq    %rbp, %rsi
        decq    %rdi
        jnz     .Lk1
.Lk1_done:
        vmulsd  %xmm9, %xmm1, %xmm1     /* * alpha                      */
        vmovsd  %xmm1, (%rbx)
        addq    $8, %rbx
        jmp     .Lj1

/* ----------------------------- next row ------------------------------- *
 *  rbx already points at &B[i+1][0] because the rows of B are contiguous;
 *  only the A pointer has to be moved to &A[i+2][i+1] (= +8*(m+1)).
 * --------------------------------------------------------------------- */
.Lnextr:
        incq    %r11
        leaq    8(%r15,%r14), %r15      /* &A[i+2][i+1]                 */
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
