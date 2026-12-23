/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C (n x n, row-major) := alpha * A * A^T + beta * C   (lower triangle j <= i only)
 *  A (n x m, row-major)
 *
 *  System V AMD64:  n->rdi, m->rsi, alpha->xmm0, beta->xmm1, C->rdx, A->rcx
 *
 *  Implementation: for each i, for each j = 0..i compute the dot product
 *  of A row i and A row j, vectorised over the m dimension with AVX packed
 *  double arithmetic (4 accumulator vectors of 4 doubles = 16 doubles / step),
 *  then write alpha*dot + beta*C[i][j].  Nothing outside C[i][j] is written.
 */

    .section .note.GNU-stack,"",@progbits

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = n       */
    movq    %rsi, %r13              /* r13 = m       */
    movq    %rdx, %r14              /* r14 = C       */
    movq    %rcx, %r15              /* r15 = A       */
    vmovapd %xmm0, %xmm8            /* xmm8 = alpha  */
    vmovapd %xmm1, %xmm9            /* xmm9 = beta   */

    testq   %r12, %r12
    jle     .Ldone
    testq   %r13, %r13
    jle     .Ldone

    xorq    %rdi, %rdi              /* i = 0 */

.Li_loop:
    movq    %rdi, %r10
    imulq   %r13, %r10
    leaq    (%r15, %r10, 8), %r10   /* r10 = A + i*m (row i of A) */

    movq    %rdi, %rbx
    imulq   %r12, %rbx
    leaq    (%r14, %rbx, 8), %rbx   /* rbx = C + i*n (row i of C, walks j) */

    movq    %rdi, %rcx
    incq    %rcx                    /* inner iterations: j = 0 .. i  */
    movq    %r15, %r11              /* r11 = A + j*m, starts at j = 0 */

.Lj_loop:
    /* ---- dot = row_i . row_j over m doubles ---- */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm3, %ymm3, %ymm3     /* scalar tail accumulator */

    xorq    %rax, %rax              /* rax = element index k */
    movq    %r13, %rdx
    shrq    $4, %rdx                /* number of 16-wide blocks */
    jz      .Ldot_tail

    .p2align 4
.Ldot_16:
    vmovupd (%r10, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    vmovupd 32(%r10, %rax, 8), %ymm0
    vmovupd 32(%r11, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5

    vmovupd 64(%r10, %rax, 8), %ymm0
    vmovupd 64(%r11, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6

    vmovupd 96(%r10, %rax, 8), %ymm0
    vmovupd 96(%r11, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7

    addq    $16, %rax
    decq    %rdx
    jnz     .Ldot_16

.Ldot_tail:
    movq    %r13, %rdx
    subq    %rax, %rdx              /* remaining elements */

.Ldot_4:                            /* 4-wide leftovers */
    cmpq    $4, %rdx
    jl      .Ldot_scalar
    vmovupd (%r10, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $4, %rax
    subq    $4, %rdx
    jmp     .Ldot_4

.Ldot_scalar:                       /* 1..3 scalar leftovers */
    testq   %rdx, %rdx
    jz      .Ldot_reduce
.Ldot_sloop:
    vmovsd  (%r10, %rax, 8), %xmm0
    vmulsd  (%r11, %rax, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    incq    %rax
    decq    %rdx
    jnz     .Ldot_sloop

.Ldot_reduce:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[0] = full sum of the vector part */
    vaddsd  %xmm3, %xmm4, %xmm4     /* plus scalar tail */

    /* C[i][j] = alpha * dot + beta * C[i][j] */
    vmulsd  %xmm8, %xmm4, %xmm4     /* alpha * dot  */
    vmulsd  %xmm9, (%rbx), %xmm0    /* beta * C[i][j] */
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx)

    addq    $8, %rbx                /* next column of C */
    leaq    (%r11, %r13, 8), %r11   /* next row of A (j -> j+1) */
    decq    %rcx
    jnz     .Lj_loop

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   syrk, .-syrk
