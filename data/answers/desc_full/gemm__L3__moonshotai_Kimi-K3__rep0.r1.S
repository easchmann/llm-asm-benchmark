    .text
    .p2align 4
    .globl gemm
    .type gemm, @function

/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk
 * xmm0 = alpha, xmm1 = beta
 * rcx = C, r8 = A, r9 = B
 */
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /*
     * Keep broadcast copies of alpha and beta throughout.
     * The low lanes of ymm12 and ymm13 are also used for scalar work.
     */
    vbroadcastsd %xmm0, %ymm12
    vbroadcastsd %xmm1, %ymm13

    xorl %r14d, %r14d                 /* i = 0 */

.Li4_test:
    leaq 4(%r14), %r10
    cmpq %rdi, %r10
    jg .Lrow_tail                     /* fewer than four rows remain */

    xorl %r15d, %r15d                 /* j = 0 */

.Lj4_test:
    leaq 4(%r15), %r10
    cmpq %rsi, %r10
    jg .Lj1_test                      /* fewer than four columns remain */

    /*
     * 4 x 4 microkernel:
     *   ymm8  = sum for row i + 0
     *   ymm9  = sum for row i + 1
     *   ymm10 = sum for row i + 2
     *   ymm11 = sum for row i + 3
     */

    /* rax, rbx, r12, r13 = pointers to the four rows of A */
    movq %r14, %rax
    imulq %rdx, %rax
    leaq (%r8,%rax,8), %rax
    leaq (%rax,%rdx,8), %rbx
    leaq (%rbx,%rdx,8), %r12
    leaq (%r12,%rdx,8), %r13

    leaq (%r9,%r15,8), %r11           /* &B[0][j] */
    xorl %r10d, %r10d                 /* k = 0 */

    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11

.Lk4x4:
    vmovupd (%r11), %ymm14            /* B[k][j..j+3] */

    vbroadcastsd (%rax), %ymm15
    vmulpd %ymm14, %ymm15, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8

    vbroadcastsd (%rbx), %ymm15
    vmulpd %ymm14, %ymm15, %ymm0
    vaddpd %ymm0, %ymm9, %ymm9

    vbroadcastsd (%r12), %ymm15
    vmulpd %ymm14, %ymm15, %ymm0
    vaddpd %ymm0, %ymm10, %ymm10

    vbroadcastsd (%r13), %ymm15
    vmulpd %ymm14, %ymm15, %ymm0
    vaddpd %ymm0, %ymm11, %ymm11

    incq %r10
    addq $8, %rax
    addq $8, %rbx
    addq $8, %r12
    addq $8, %r13
    leaq (%r11,%rsi,8), %r11          /* next row of B */
    cmpq %rdx, %r10
    jb .Lk4x4

    /* rax = &C[i][j]  (base row i, plus column offset j) */
    movq %r14, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %rax

    /* Row i + 0 */
    vmulpd %ymm8, %ymm12, %ymm0       /* alpha * sum */
    vmulpd (%rax), %ymm13, %ymm1      /* beta * old C */
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    leaq (%rax,%rsi,8), %rax

    /* Row i + 1 */
    vmulpd %ymm9, %ymm12, %ymm0
    vmulpd (%rax), %ymm13, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    leaq (%rax,%rsi,8), %rax

    /* Row i + 2 */
    vmulpd %ymm10, %ymm12, %ymm0
    vmulpd (%rax), %ymm13, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    leaq (%rax,%rsi,8), %rax

    /* Row i + 3 */
    vmulpd %ymm11, %ymm12, %ymm0
    vmulpd (%rax), %ymm13, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq $4, %r15
    jmp .Lj4_test

    /*
     * Remaining one to three columns for a complete block of four rows.
     * Process one column and all four rows at a time.
     */
.Lj1_test:
    cmpq %rsi, %r15
    jge .Lnext_i4

    /* Set up the four A-row pointers. */
    movq %r14, %rax
    imulq %rdx, %rax
    leaq (%r8,%rax,8), %rax
    leaq (%rax,%rdx,8), %rbx
    leaq (%rbx,%rdx,8), %r12
    leaq (%r12,%rdx,8), %r13

    leaq (%r9,%r15,8), %r11           /* &B[0][j] */
    xorl %r10d, %r10d                 /* k = 0 */

    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9
    vxorpd %xmm10, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11

.Lk4x1:
    vmovsd (%r11), %xmm14             /* B[k][j] */

    vmovsd (%rax), %xmm15
    vmulsd %xmm14, %xmm15, %xmm15
    vaddsd %xmm15, %xmm8, %xmm8

    vmovsd (%rbx), %xmm15
    vmulsd %xmm14, %xmm15, %xmm15
    vaddsd %xmm15, %xmm9, %xmm9

    vmovsd (%r12), %xmm15
    vmulsd %xmm14, %xmm15, %xmm15
    vaddsd %xmm15, %xmm10, %xmm10

    vmovsd (%r13), %xmm15
    vmulsd %xmm14, %xmm15, %xmm15
    vaddsd %xmm15, %xmm11, %xmm11

    incq %r10
    addq $8, %rax
    addq $8, %rbx
    addq $8, %r12
    addq $8, %r13
    leaq (%r11,%rsi,8), %r11
    cmpq %rdx, %r10
    jb .Lk4x1

    /* rax = &C[i][j] */
    movq %r14, %rax
    imulq %rsi, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %rax

    vmulsd %xmm8, %xmm12, %xmm8       /* alpha * sum */
    vmovsd (%rax), %xmm15
    vmulsd %xmm15, %xmm13, %xmm15     /* beta * old C */
    vaddsd %xmm15, %xmm8, %xmm8
    vmovsd %xmm8, (%rax)
    leaq (%rax,%rsi,8), %rax

    vmulsd %xmm9, %xmm12, %xmm9
    vmovsd (%rax), %xmm15
    vmulsd %xmm15, %xmm13, %xmm15
    vaddsd %xmm15, %xmm9, %xmm9
    vmovsd %xmm9, (%rax)
    leaq (%rax,%rsi,8), %rax

    vmulsd %xmm10, %xmm12, %xmm10
    vmovsd (%rax), %xmm15
    vmulsd %xmm15, %xmm13, %xmm15
    vaddsd %xmm15, %xmm10, %xmm10
    vmovsd %xmm10, (%rax)
    leaq (%rax,%rsi,8), %rax

    vmulsd %xmm11, %xmm12, %xmm11
    vmovsd (%rax), %xmm15
    vmulsd %xmm15, %xmm13, %xmm15
    vaddsd %xmm15, %xmm11, %xmm11
    vmovsd %xmm11, (%rax)

    incq %r15
    jmp .Lj1_test

.Lnext_i4:
    addq $4, %r14
    jmp .Li4_test

    /*
     * Generic one-row implementation used when fewer than four rows
     * remain.  It handles full groups of four columns and the scalar
     * column tail.
     */
.Lrow_tail:
    cmpq %rdi, %r14
    jge .Ldone

    /* rax = &A[i][0] */
    movq %r14, %rax
    imulq %rdx, %rax
    leaq (%r8,%rax,8), %rax

    /* rbx = &C[i][0] */
    movq %r14, %rbx
    imulq %rsi, %rbx
    leaq (%rcx,%rbx,8), %rbx

    xorl %r15d, %r15d                 /* j = 0 */

.Lrow_vec_test:
    leaq 4(%r15), %r10
    cmpq %rsi, %r10
    jg .Lrow_scalar_test

    leaq (%r9,%r15,8), %r11           /* &B[0][j] */
    xorl %r10d, %r10d                 /* k = 0 */
    vxorpd %ymm8, %ymm8, %ymm8

.Lrow_vec_k:
    vbroadcastsd (%rax,%r10,8), %ymm15
    vmulpd (%r11), %ymm15, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8

    incq %r10
    leaq (%r11,%rsi,8), %r11
    cmpq %rdx, %r10
    jb .Lrow_vec_k

    vmulpd %ymm8, %ymm12, %ymm0       /* alpha * sum */
    vmulpd (%rbx,%r15,8), %ymm13, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r15,8)

    addq $4, %r15
    jmp .Lrow_vec_test

.Lrow_scalar_test:
    cmpq %rsi, %r15
    jge .Lnext_row

    leaq (%r9,%r15,8), %r11
    xorl %r10d, %r10d
    vxorpd %xmm8, %xmm8, %xmm8

.Lrow_scalar_k:
    vmovsd (%rax,%r10,8), %xmm15
    vmulsd (%r11), %xmm15, %xmm15
    vaddsd %xmm15, %xmm8, %xmm8

    incq %r10
    leaq (%r11,%rsi,8), %r11
    cmpq %rdx, %r10
    jb .Lrow_scalar_k

    vmulsd %xmm8, %xmm12, %xmm8       /* alpha * sum */
    vmovsd (%rbx,%r15,8), %xmm15
    vmulsd %xmm15, %xmm13, %xmm15     /* beta * old C */
    vaddsd %xmm15, %xmm8, %xmm8
    vmovsd %xmm8, (%rbx,%r15,8)

    incq %r15
    jmp .Lrow_scalar_test

.Lnext_row:
    incq %r14
    jmp .Lrow_tail

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
