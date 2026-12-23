.text
.globl trmm
.type trmm, @function

/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * Arguments:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Each row is accumulated in place, with k increasing, and is multiplied
 * by alpha only after all of its contributions have been added.
 */
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    leaq    0(, %rdi, 8), %r14      /* r14 = A row stride in bytes */
    leaq    0(, %rsi, 8), %r15      /* r15 = B row stride in bytes */

    movq    %r13, %r9
    andq    $-4, %r9                /* r9 = n rounded down to a multiple of 4 */

    movq    %rcx, %rbp              /* rbp = &B[i][0] */
    xorl    %ebx, %ebx              /* rbx = i = 0 */
    vbroadcastsd %xmm0, %ymm4       /* four copies of alpha */

.Lrow_loop:
    leaq    1(%rbx), %rax           /* rax = k = i + 1 */
    cmpq    %r12, %rax
    jae     .Lscale_row             /* no subdiagonal contributions */

    /* r10 = &A[k][i] = A + (k*m + i) */
    movq    %rax, %r10
    imulq   %r12, %r10
    addq    %rbx, %r10
    leaq    (%rdx, %r10, 8), %r10

    /* The first source row is B[i+1]. */
    leaq    (%rbp, %r15, 1), %r11

.Lk_loop:
    vbroadcastsd (%r10), %ymm1      /* coefficient A[k][i] */
    xorl    %r8d, %r8d              /* r8 = j */

    testq   %r9, %r9
    je      .Lk_scalar_test

.Lk_vector_loop:
    vmovupd (%rbp, %r8, 8), %ymm2
    vmovupd (%r11, %r8, 8), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %r8, 8)

    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lk_vector_loop

.Lk_scalar_test:
    cmpq    %r13, %r8
    jae     .Lk_done

.Lk_scalar_loop:
    vmovsd  (%rbp, %r8, 8), %xmm2
    vmulsd  (%r11, %r8, 8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %r8, 8)

    incq    %r8
    cmpq    %r13, %r8
    jb      .Lk_scalar_loop

.Lk_done:
    incq    %rax                    /* ++k */
    addq    %r14, %r10              /* next A row, same column i */
    addq    %r15, %r11              /* next B source row */
    cmpq    %r12, %rax
    jb      .Lk_loop

.Lscale_row:
    xorl    %r8d, %r8d              /* j = 0 */

    testq   %r9, %r9
    je      .Lscale_scalar_test

.Lscale_vector_loop:
    vmovupd (%rbp, %r8, 8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %r8, 8)

    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lscale_vector_loop

.Lscale_scalar_test:
    cmpq    %r13, %r8
    jae     .Lrow_done

.Lscale_scalar_loop:
    vmovsd  (%rbp, %r8, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %r8, 8)

    incq    %r8
    cmpq    %r13, %r8
    jb      .Lscale_scalar_loop

.Lrow_done:
    addq    %r15, %rbp              /* advance to B[i+1] */
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
