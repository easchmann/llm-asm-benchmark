/*  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *  A is an n x n matrix, row-major:  element (i, j) = A[i*n + j]
 *
 *      x1[i] += sum_j A[i*n + j] * y_1[j]          (A * y_1)
 *      x2[j] += sum_i A[i*n + j] * y_2[i]          (A^T * y_2)
 *
 *  The transpose product is evaluated row-by-row of A as well, so that both
 *  A and x2 are traversed sequentially (no column strides).
 *
 *  System V AMD64:  rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
 */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12              /* r12 = n                      */
        testq   %r12, %r12
        jle     .Ldone

/* ================================================================
 *  1)  x1 += A * y_1        (row-wise dot products)
 * ================================================================ */
        xorq    %rbx, %rbx              /* i = 0                        */
.Lrow1:
        movq    %rbx, %rax
        imulq   %r12, %rax              /* i * n                        */
        leaq    (%r9,%rax,8), %r10      /* r10 = &A[i*n]                */

        vpxor   %ymm0, %ymm0, %ymm0     /* acc0: lanes j .. j+3         */
        vpxor   %ymm1, %ymm1, %ymm1     /* acc1: lanes j+4 .. j+7       */
        vxorps  %xmm2, %xmm2, %xmm2     /* scalar tail accumulator      */

        movq    %r12, %r11
        andq    $7, %r11                /* r11 = n % 8   (tail elements)*/
        movq    %r12, %rax
        subq    %r11, %rax              /* rax = n - n%8 (j bound)      */

        xorq    %r13, %r13              /* j = 0                        */
        testq   %rax, %rax
        je      .Lrow1_tail

        .p2align 4
.Lrow1_vec:                             /* 8 elements per iteration     */
        vmovupd (%r10,%r13,8), %ymm3
        vmovupd (%rcx,%r13,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        vmovupd 32(%r10,%r13,8), %ymm3
        vmovupd 32(%rcx,%r13,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $8, %r13
        cmpq    %rax, %r13
        jb      .Lrow1_vec

.Lrow1_tail:
        cmpq    $4, %r11                /* full vector pair left?       */
        jb      .Lrow1_scalar
        vmovupd (%r10,%rax,8), %ymm3
        vmovupd (%rcx,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %r11

.Lrow1_scalar:                          /* remaining 0..3 elements      */
        testq   %r11, %r11
        je      .Lrow1_reduce
.Lrow1_sloop:
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        decq    %r11
        jnz     .Lrow1_sloop

.Lrow1_reduce:                          /* horizontal reduction         */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = full sum           */
        vaddsd  %xmm2, %xmm0, %xmm0     /* + scalar tail                */

        vmovsd  (%rsi,%rbx,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rbx,8)    /* x1[i] += dot                 */

        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow1

/* ================================================================
 *  2)  x2 += A^T * y_2      (done row-wise of A: x2[j] += row[i,j]*s)
 * ================================================================ */
        xorq    %rbx, %rbx              /* i = 0                        */
.Lrow2:
        vmovsd  (%r8,%rbx,8), %xmm5
        vbroadcastsd %xmm5, %ymm5       /* ymm5 = y_2[i]                */
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r9,%rax,8), %r10      /* r10 = &A[i*n]                */

        movq    %r12, %r11
        andq    $7, %r11
        movq    %r12, %rax
        subq    %r11, %rax

        xorq    %r13, %r13              /* j = 0                        */
        testq   %rax, %rax
        je      .Lrow2_tail

        .p2align 4
.Lrow2_vec:                             /* 8 elements per iteration     */
        vmovupd (%rdx,%r13,8), %ymm0
        vmovupd (%r10,%r13,8), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r13,8)

        vmovupd 32(%rdx,%r13,8), %ymm0
        vmovupd 32(%r10,%r13,8), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 32(%rdx,%r13,8)

        addq    $8, %r13
        cmpq    %rax, %r13
        jb      .Lrow2_vec

.Lrow2_tail:
        cmpq    $4, %r11
        jb      .Lrow2_scalar
        vmovupd (%rdx,%rax,8), %ymm0
        vmovupd (%r10,%rax,8), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        subq    $4, %r11

.Lrow2_scalar:                          /* remaining 0..3 elements      */
        testq   %r11, %r11
        je      .Lrow2_next
.Lrow2_sloop:
        vmovsd  (%rdx,%rax,8), %xmm0
        vmovsd  (%r10,%rax,8), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        addq    $1, %rax
        decq    %r11
        jnz     .Lrow2_sloop

.Lrow2_next:
        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow2

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
