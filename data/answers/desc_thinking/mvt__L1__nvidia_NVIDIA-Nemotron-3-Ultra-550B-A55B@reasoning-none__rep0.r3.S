/* mvt.S - x86-64 AT&T assembly implementation of mvt kernel
 *
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   x1[i] += sum_j A[i][j] * y_1[j]   (row-wise matrix-vector multiply)
 *   x2[i] += sum_j A[j][i] * y_2[j]   (column-wise matrix-vector multiply)
 */

.section .text
.global mvt
.type mvt, @function
.align 32

mvt:
    /* System V AMD64 ABI register mapping:
     *   RDI = n
     *   RSI = x1
     *   RDX = x2
     *   RCX = y_1
     *   R8  = y_2
     *   R9  = A
     *
     * Callee-saved registers we use: rbx, rbp, r12-r15
     */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r13        /* r13 = n */
    movq    %rsi, %r14        /* r14 = x1 */
    movq    %rdx, %r15        /* r15 = x2 */
    movq    %rcx, %r12        /* r12 = y_1 */
    movq    %r8,  %rbx        /* rbx = y_2 */
    movq    %r9,  %rbp        /* rbp = A (original, preserved) */

    testq   %r13, %r13
    jle     .Lreturn

    /* ============================================================
     * LOOP 1: x1[i] += sum_j A[i][j] * y_1[j]   (row-wise)
     * Process 4 rows at a time with AVX2
     * ============================================================ */

    movq    %rbp, %r10        /* r10 = current row base (A + i*n*8) */
    movq    %r14, %r11        /* r11 = current x1 pointer */

    movq    %r13, %rax
    shrq    $2, %rax          /* rax = n / 4 (number of 4-row groups) */
    testq   %rax, %rax
    je      .Lrow_tail

.align 16
.Lrow_loop4:
    /* Row pointers for 4 consecutive rows */
    movq    %r10, %rdi                    /* row0 */
    leaq    (%r10,%r13,8), %rsi           /* row1 = row0 + n*8 */
    leaq    (%rsi,%r13,8), %rdx           /* row2 = row0 + 2*n*8 */
    leaq    (%rdx,%r13,8), %rcx           /* row3 = row0 + 3*n*8 */

    vxorpd  %ymm0, %ymm0, %ymm0           /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1           /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2           /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3           /* acc3 */

    movq    %r13, %r8                     /* inner counter = n */
    movq    %r12, %r9                     /* y_1 pointer */

    /* Process 4 elements per iteration (AVX2 256-bit = 4 doubles) */
    shrq    $2, %r8                       /* r8 = n/4 */
    testq   %r8, %r8
    je      .Lrow_inner_cleanup

.align 16
.Lrow_inner4x4:
    /* Load 4 y_1 elements */
    vmovupd (%r9), %ymm4                  /* y_1[j..j+3] */

    /* Load 4 elements from each of 4 rows */
    vmovupd (%rdi), %ymm5                 /* row0[j..j+3] */
    vmovupd (%rsi), %ymm6                 /* row1[j..j+3] */
    vmovupd (%rdx), %ymm7                 /* row2[j..j+3] */
    vmovupd (%rcx), %ymm8                 /* row3[j..j+3] */

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm5, %ymm5           /* row0 * y_1 */
    vmulpd  %ymm4, %ymm6, %ymm6           /* row1 * y_1 */
    vmulpd  %ymm4, %ymm7, %ymm7           /* row2 * y_1 */
    vmulpd  %ymm4, %ymm8, %ymm8           /* row3 * y_1 */

    vaddpd  %ymm5, %ymm0, %ymm0           /* acc0 += row0*y_1 */
    vaddpd  %ymm6, %ymm1, %ymm1           /* acc1 += row1*y_1 */
    vaddpd  %ymm7, %ymm2, %ymm2           /* acc2 += row2*y_1 */
    vaddpd  %ymm8, %ymm3, %ymm3           /* acc3 += row3*y_1 */

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r9

    decq    %r8
    jne     .Lrow_inner4x4

.Lrow_inner_cleanup:
    /* Handle remaining 1, 2, 3 elements (n % 4) */
    movq    %r13, %r8
    andq    $3, %r8
    testq   %r8, %r8
    je      .Lrow_inner_done

.Lrow_inner_scalar:
    vmovsd  (%r9), %xmm4                  /* y_1[j] */
    vmovsd  (%rdi), %xmm5                 /* row0[j] */
    vmovsd  (%rsi), %xmm6                 /* row1[j] */
    vmovsd  (%rdx), %xmm7                 /* row2[j] */
    vmovsd  (%rcx), %xmm8                 /* row3[j] */

    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8

    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r9
    decq    %r8
    jne     .Lrow_inner_scalar

.Lrow_inner_done:
    /* Horizontal sum and store to x1 */
    /* acc0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  (%r11), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    /* acc1 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  8(%r11), %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r11)

    /* acc2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  16(%r11), %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r11)

    /* acc3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd  24(%r11), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r11)

    /* Advance to next 4-row group */
    addq    $32, %r11                     /* x1 += 4 elements */
    leaq    (%r10,%r13,8), %rdx           /* rdx = r10 + n*8 */
    addq    %rdx, %rdx                    /* rdx = r10 + 2*n*8 */
    addq    %rdx, %r10                    /* r10 += 4*n*8 (4 rows) */

    decq    %rax
    jne     .Lrow_loop4

.Lrow_tail:
    /* Process remaining 1, 2, or 3 rows */
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lrow_done

.align 16
.Lrow_tail_loop:
    /* Single row vectorized */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rdi
    movq    %r12, %rsi
    movq    %r13, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    je      .Lrow_tail_cleanup

.Lrow_tail_vec:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r8
    jne     .Lrow_tail_vec

.Lrow_tail_cleanup:
    movq    %r13, %r8
    andq    $3, %r8
    testq   %r8, %r8
    je      .Lrow_tail_hadd

.Lrow_tail_scalar:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r8
    jne     .Lrow_tail_scalar

.Lrow_tail_hadd:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  (%r11), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r11
    leaq    (%r10,%r13,8), %r10          /* next row */
    decq    %rax
    jne     .Lrow_tail_loop

.Lrow_done:
    /* ============================================================
     * LOOP 2: x2[i] += sum_j A[j][i] * y_2[j]   (column-wise)
     * Strided access - process 4 columns at a time
     * ============================================================ */

    movq    %rbp, %r10        /* r10 = A (original) */
    movq    %r15, %r11        /* r11 = x2 pointer */
    movq    %rbx, %r12        /* r12 = y_2 */

    movq    %r13, %rax
    shrq    $2, %rax          /* n/4 */
    testq   %rax, %rax
    je      .Lcol_tail

.align 16
.Lcol_loop4:
    /* 4 columns: base_col, base_col+1, base_col+2, base_col+3 */
    vxorpd  %xmm0, %xmm0, %xmm0   /* acc0 */
    vxorpd  %xmm1, %xmm1, %xmm1   /* acc1 */
    vxorpd  %xmm2, %xmm2, %xmm2   /* acc2 */
    vxorpd  %xmm3, %xmm3, %xmm3   /* acc3 */

    /* Column pointers for j=0 */
    movq    %r10, %rdi            /* col0 = A + 0 */
    leaq    8(%r10), %rsi         /* col1 = A + 8 */
    leaq    16(%r10), %rdx        /* col2 = A + 16 */
    leaq    24(%r10), %rcx        /* col3 = A + 24 */

    movq    %r13, %r8             /* n */
    movq    %r12, %r9             /* y_2 */

    /* Inner loop over rows j - process 2 rows per iteration */
    shrq    $1, %r8               /* r8 = n/2 */
    testq   %r8, %r8
    je      .Lcol_inner_odd

.align 16
.Lcol_inner2:
    /* Load 2 y_2 values */
    vmovsd  (%r9), %xmm4          /* y_2[j] */
    vmovsd  8(%r9), %xmm5         /* y_2[j+1] */

    /* Load A[j][col] for 4 columns, 2 rows = 8 values */
    vmovsd  (%rdi), %xmm6         /* A[j][c0] */
    vmovsd  (%rsi), %xmm7         /* A[j][c1] */
    vmovsd  (%rdx), %xmm8         /* A[j][c2] */
    vmovsd  (%rcx), %xmm9         /* A[j][c3] */

    /* Row stride = n*8. Compute next row pointers */
    leaq    (%rdi,%r13,8), %r14   /* r14 = A[j+1][c0] */
    leaq    (%rsi,%r13,8), %r15   /* r15 = A[j+1][c1] */
    vmovsd  (%r14), %xmm10        /* A[j+1][c0] */
    vmovsd  (%r15), %xmm11        /* A[j+1][c1] */
    leaq    (%rdx,%r13,8), %r14   /* r14 = A[j+1][c2] */
    leaq    (%rcx,%r13,8), %r15   /* r15 = A[j+1][c3] */
    vmovsd  (%r14), %xmm12        /* A[j+1][c2] */
    vmovsd  (%r15), %xmm13        /* A[j+1][c3] */

    /* Multiply and accumulate */
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm9, %xmm9

    vmulsd  %xmm5, %xmm10, %xmm10
    vmulsd  %xmm5, %xmm11, %xmm11
    vmulsd  %xmm5, %xmm12, %xmm12
    vmulsd  %xmm5, %xmm13, %xmm13

    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm9, %xmm3, %xmm3

    vaddsd  %xmm10, %xmm0, %xmm0
    vaddsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm13, %xmm3, %xmm3

    /* Advance column pointers by 2 rows (2*n*8) */
    leaq    (%rdi,%r13,8), %r14
    leaq    (%r14,%r13,8), %rdi
    leaq    (%rsi,%r13,8), %r14
    leaq    (%r14,%r13,8), %rsi
    leaq    (%rdx,%r13,8), %r14
    leaq    (%r14,%r13,8), %rdx
    leaq    (%rcx,%r13,8), %r14
    leaq    (%r14,%r13,8), %rcx
    addq    $16, %r9              /* y_2 += 2 */

    decq    %r8
    jne     .Lcol_inner2

.Lcol_inner_odd:
    testb   $1, %r13b             /* n odd? */
    je      .Lcol_store4

    /* One more row */
    vmovsd  (%r9), %xmm4          /* y_2[j] */
    vmovsd  (%rdi), %xmm5
    vmovsd  (%rsi), %xmm6
    vmovsd  (%rdx), %xmm7
    vmovsd  (%rcx), %xmm8

    vmulsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8

    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3

.Lcol_store4:
    /* Store to x2 */
    vmovsd  (%r11), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11)

    vmovsd  8(%r11), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%r11)

    vmovsd  16(%r11), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%r11)

    vmovsd  24(%r11), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%r11)

    /* Advance to next 4-column group */
    addq    $32, %r11             /* x2 += 4 */
    addq    $32, %r10             /* A base += 4 columns */

    decq    %rax
    jne     .Lcol_loop4

.Lcol_tail:
    /* Process remaining 1, 2, 3 columns */
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lreturn

.align 16
.Lcol_tail_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rdi            /* column pointer */
    movq    %r12, %rsi            /* y_2 */
    movq    %r13, %r8             /* n */

    shrq    $1, %r8
    testq   %r8, %r8
    je      .Lcol_tail_odd

.Lcol_tail_vec2:
    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    leaq    (%rdi,%r13,8), %r14
    vmovsd  (%r14), %xmm4

    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    leaq    (%rdi,%r13,8), %r14
    leaq    (%r14,%r13,8), %rdi
    addq    $16, %rsi
    decq    %r8
    jne     .Lcol_tail_vec2

.Lcol_tail_odd:
    testb   $1, %r13b
    je      .Lcol_tail_store
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lcol_tail_store:
    vmovsd  (%r11), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)

    addq    $8, %r11
    addq    $8, %r10
    decq    %rax
    jne     .Lcol_tail_loop

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
