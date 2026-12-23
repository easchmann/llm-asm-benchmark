/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 calling convention:
 *      rdi = n
 *      xmm0 = alpha
 *      xmm1 = beta
 *      rsi = A
 *      rdx = B
 *      rcx = tmp
 *      r8  = x
 *      r9  = y
 *
 * Register usage inside the body:
 *      rbx = 8*n           (row stride in bytes)
 *      rbp = A + n*n8      (one past the end of the matrix)
 *      r12 = &A[i*n]
 *      r13 = &B[i*n]
 *      r14 = x
 *      r15 = &tmp[i]
 *      rdi = &y[i]
 *
 * The arithmetic follows exactly the sequential recurrence of the C code:
 *      tmp[i] = A[i][j]*x[j] + tmp[i];
 *      y[i]   = B[i][j]*x[j] + y[i];
 * (multiply first, then add, j increasing) and finally
 *      y[i] = alpha*tmp[i] + beta*y[i].
 * Four consecutive rows are processed together, which gives four
 * independent accumulation chains without changing any rounding.
 */

        .text
        .globl  gesummv
        .type   gesummv,@function
        .p2align 4

gesummv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rbx = n*8 : stride between two rows */
        movq    %rdi, %rbx
        shlq    $3, %rbx

        /* rbp = one past the last row of A  (= A + n*n8) */
        movq    %rbx, %rax
        imulq   %rdi, %rax              /* (8n)*n = n*n8 bytes */
        addq    %rsi, %rax
        movq    %rax, %rbp

        movq    %rsi, %r12              /* A row pointer  */
        movq    %rdx, %r13              /* B row pointer  */
        movq    %r8,  %r14              /* x              */
        movq    %rcx, %r15              /* tmp pointer    */
        movq    %r9,  %rdi              /* y pointer      */

        /* ---------- four rows at a time ---------- */
        .p2align 4
.Lblock_test:
        leaq    (%r12,%rbx,4), %rax     /* first row after the block  */
        cmpq    %rbp, %rax
        ja      .Ltail_test             /* fewer than 4 rows left     */

.Lblock:
        /* row pointers for rows i+1, i+2, i+3 of A and B */
        leaq    (%r12,%rbx,1), %rsi             /* A1 */
        leaq    (%r12,%rbx,2), %rdx             /* A2 */
        leaq    (%rdx,%rbx,1), %rcx             /* A3 */
        leaq    (%r13,%rbx,1), %r8              /* B1 */
        leaq    (%r13,%rbx,2), %r9              /* B2 */
        leaq    (%r9,%rbx,1),  %r10             /* B3 */

        /* accumulators: xmm5/6, xmm7/8, xmm9/10, xmm11/12 */
        xorpd   %xmm5,  %xmm5
        xorpd   %xmm6,  %xmm6
        xorpd   %xmm7,  %xmm7
        xorpd   %xmm8,  %xmm8
        xorpd   %xmm9,  %xmm9
        xorpd   %xmm10, %xmm10
        xorpd   %xmm11, %xmm11
        xorpd   %xmm12, %xmm12

        xorl    %r11d, %r11d            /* byte offset of column j */
        .p2align 4
.Linner:
        movsd   (%r14,%r11,1), %xmm2            /* x[j] */

        /* row i */
        movsd   (%r12,%r11,1), %xmm3
        movsd   (%r13,%r11,1), %xmm4
        mulsd   %xmm2, %xmm3
        mulsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm6

        /* row i+1 */
        movsd   (%rsi,%r11,1), %xmm3
        movsd   (%r8,%r11,1),  %xmm4
        mulsd   %xmm2, %xmm3
        mulsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm7
        addsd   %xmm4, %xmm8

        /* row i+2 */
        movsd   (%rdx,%r11,1), %xmm3
        movsd   (%r9,%r11,1),  %xmm4
        mulsd   %xmm2, %xmm3
        mulsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm9
        addsd   %xmm4, %xmm10

        /* row i+3 */
        movsd   (%rcx,%r11,1), %xmm3
        movsd   (%r10,%r11,1), %xmm4
        mulsd   %xmm2, %xmm3
        mulsd   %xmm2, %xmm4
        addsd   %xmm3, %xmm11
        addsd   %xmm4, %xmm12

        addq    $8, %r11
        cmpq    %rbx, %r11
        jb      .Linner

        /* tmp[i..i+3] = A dot x */
        movsd   %xmm5,  (%r15)
        movsd   %xmm7,  8(%r15)
        movsd   %xmm9,  16(%r15)
        movsd   %xmm11, 24(%r15)
        addq    $32, %r15

        /* y[i] = alpha*tmp[i] + beta*y[i]  (y[i] currently holds B dot x) */
        mulsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, (%rdi)

        mulsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 8(%rdi)

        mulsd   %xmm0, %xmm9
        mulsd   %xmm1, %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm9, 16(%rdi)

        mulsd   %xmm0, %xmm11
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, 24(%rdi)
        addq    $32, %rdi

        /* advance to the next block of rows */
        leaq    (%r12,%rbx,4), %r12
        leaq    (%r13,%rbx,4), %r13

        leaq    (%r12,%rbx,4), %rax
        cmpq    %rbp, %rax
        jbe     .Lblock

        /* ---------- remaining rows (1..3) ---------- */
.Ltail_test:
        cmpq    %rbp, %r12
        jae     .Ldone

        .p2align 4
.Ltail:
        xorpd   %xmm2, %xmm2            /* sumA */
        xorpd   %xmm3, %xmm3            /* sumB */
        xorl    %r11d, %r11d

        .p2align 4
.Ltail_inner:
        movsd   (%r14,%r11,1), %xmm4            /* x[j] */
        movsd   (%r12,%r11,1), %xmm5            /* A[i][j] */
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2
        movsd   (%r13,%r11,1), %xmm5            /* B[i][j] */
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm3
        addq    $8, %r11
        cmpq    %rbx, %r11
        jb      .Ltail_inner

        movsd   %xmm2, (%r15)                   /* tmp[i] */
        addq    $8, %r15
        mulsd   %xmm0, %xmm2                    /* alpha * tmp[i] */
        mulsd   %xmm1, %xmm3                    /* beta  * y[i]   */
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rdi)                   /* y[i]           */
        addq    $8, %rdi

        addq    %rbx, %r12                      /* next row of A */
        addq    %rbx, %r13                      /* next row of B */
        cmpq    %rbp, %r12
        jb      .Ltail

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
