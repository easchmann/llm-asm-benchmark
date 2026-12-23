/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64, GNU assembler (AT&T syntax).
 *
 * Args: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, u1=rdx, v1=rcx, u2=r8,
 *       v2=r9, w=[rbp+16], x=[rbp+24], y=[rbp+32], z=[rbp+40]
 *
 * All packed memory operands are loaded with vmovupd first and all
 * packed arithmetic is done register-to-register, since VEX-encoded
 * packed pd instructions with a memory operand require 32-byte
 * alignment, which arbitrary row strides do not guarantee.
 */
    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* rbx = n                          */
    movq    %rsi, %r10              /* r10 = A                          */
    movq    %rdx, %r11              /* r11 = u1                         */
    movq    %rcx, %r12              /* r12 = v1                         */
    movq    %r8,  %r13              /* r13 = u2                         */
    movq    %r9,  %r14              /* r14 = v2                         */
    movq    24(%rbp), %r15          /* r15 = x                          */
    /* alpha in xmm0, beta in xmm1;
       w = 16(%rbp), y = 32(%rbp), z = 40(%rbp) */

/* ------------------------------------------------------------------
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ---------------------------------------------------------------- */
    xorl    %edx, %edx              /* i = 0 */
    movq    %r10, %rax              /* rax = current row of A */
    movq    %rbx, %r8
    andq    $-4, %r8                /* r8 = n & ~3 : vector element count */
.Lp1_i:
    vmovsd  (%r11,%rdx,8), %xmm4    /* u1[i] */
    vbroadcastsd %xmm4, %ymm4        /* ymm4 = u1[i] broadcast */
    vmovsd  (%r13,%rdx,8), %xmm5    /* u2[i] */
    vbroadcastsd %xmm5, %ymm5        /* ymm5 = u2[i] broadcast */
    xorl    %ecx, %ecx              /* j = 0 */
.Lp1_v:
    cmpq    %r8, %rcx
    jae     .Lp1_tail
    vmovupd (%rax,%rcx,8), %ymm2            /* A block */
    vmovupd (%r12,%rcx,8), %ymm3            /* v1 block */
    vmulpd  %ymm4, %ymm3, %ymm3             /* v1[j]*u1[i] */
    vaddpd  %ymm3, %ymm2, %ymm2             /* A + u1v1 */
    vmovupd (%r14,%rcx,8), %ymm3            /* v2 block */
    vmulpd  %ymm5, %ymm3, %ymm3             /* v2[j]*u2[i] */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp1_v
.Lp1_tail:
    cmpq    %rbx, %rcx
    jae     .Lp1_iend
    vmovsd  (%r12,%rcx,8), %xmm2            /* v1[j] */
    vmulsd  %xmm4, %xmm2, %xmm2             /* v1[j]*u1[i] */
    vmovsd  (%r14,%rcx,8), %xmm3            /* v2[j] */
    vmulsd  %xmm5, %xmm3, %xmm3             /* v2[j]*u2[i] */
    vaddsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax,%rcx,8), %xmm3, %xmm3     /* + A[i][j] */
    vmovsd  %xmm3, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Lp1_tail
.Lp1_iend:
    incq    %rdx
    leaq    (%rax,%rbx,8), %rax
    cmpq    %rbx, %rdx
    jb      .Lp1_i

/* ------------------------------------------------------------------
 * Phase 2: x[i] += beta * (A^T y)[i]  (row by row), then x += z      */
/* ------------------------------------------------------------------ */
    movq    32(%rbp), %r8           /* r8 = y */
    movq    %r10, %rsi              /* rsi = current row of A (row j) */
    xorl    %eax, %eax              /* j = 0 */
.Lp2_j:
    cmpq    %rbx, %rax
    jae     .Lp2_z
    vmovsd  (%r8,%rax,8), %xmm2             /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2             /* beta * y[j] */
    vbroadcastsd %xmm2, %ymm2
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %edi, %edi
.Lp2_v:
    cmpq    %rcx, %rdi
    jae     .Lp2_t
    vmovupd (%rsi,%rdi,8), %ymm3            /* A[j][i..i+3] */
    vmulpd  %ymm2, %ymm3, %ymm3             /* (beta*y[j]) * A[j][i] */
    vmovupd (%r15,%rdi,8), %ymm4            /* x[i..i+3] */
    vaddpd  %ymm3, %ymm4, %ymm4             /* + x[i] */
    vmovupd %ymm4, (%r15,%rdi,8)
    addq    $4, %rdi
    jmp     .Lp2_v
.Lp2_t:
    cmpq    %rbx, %rdi
    jae     .Lp2_jnext
    vmovsd  (%rsi,%rdi,8), %xmm4            /* A[j][i] */
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r15,%rdi,8), %xmm4, %xmm4     /* + x[i] */
    vmovsd  %xmm4, (%r15,%rdi,8)
    incq    %rdi
    jmp     .Lp2_t
.Lp2_jnext:
    leaq    (%rsi,%rbx,8), %rsi
    incq    %rax
    jmp     .Lp2_j

.Lp2_z:
    movq    40(%rbp), %r9           /* r9 = z */
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %edi, %edi
.Lp2_zv:
    cmpq    %rcx, %rdi
    jae     .Lp2_zt
    vmovupd (%r15,%rdi,8), %ymm2
    vmovupd (%r9,%rdi,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rdi,8)
    addq    $4, %rdi
    jmp     .Lp2_zv
.Lp2_zt:
    cmpq    %rbx, %rdi
    jae     .Lp3
    vmovsd  (%r15,%rdi,8), %xmm2
    vaddsd  (%r9,%rdi,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rdi,8)
    incq    %rdi
    jmp     .Lp2_zt

/* ------------------------------------------------------------------
 * Phase 3: w[i] += alpha * sum_j A[i][j] * x[j]   (x already updated) */
/* ------------------------------------------------------------------ */
.Lp3:
    movq    16(%rbp), %r9           /* r9 = w */
    movq    %r10, %rsi              /* rsi = current row of A */
    xorl    %eax, %eax              /* i = 0 */
.Lp3_i:
    cmpq    %rbx, %rax
    jae     .Lp3_end
    vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator = 0 */
    movq    %rbx, %r8
    andq    $-4, %r8
    xorl    %edi, %edi
.Lp3_v:
    cmpq    %r8, %rdi
    jae     .Lp3_t
    vmovupd (%rsi,%rdi,8), %ymm3            /* A[i][j..j+3] */
    vmovupd (%r15,%rdi,8), %ymm4            /* x[j..j+3] */
    vmulpd  %ymm4, %ymm3, %ymm3             /* A * x */
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdi
    jmp     .Lp3_v
.Lp3_t:
    cmpq    %rbx, %rdi
    jae     .Lp3_h
    vmovsd  (%rsi,%rdi,8), %xmm3            /* A[i][j] */
    vmulsd  (%r15,%rdi,8), %xmm3, %xmm3     /* * x[j] */
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rdi
    jmp     .Lp3_t
.Lp3_h:
    vhaddpd %ymm2, %ymm2, %ymm2             /* pairwise horizontal add */
    vhaddpd %ymm2, %ymm2, %ymm2             /* lane 0 = total sum */
    vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * sum */
    vaddsd  (%r9,%rax,8), %xmm2, %xmm2      /* + w[i] */
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    leaq    (%rsi,%rbx,8), %rsi
    jmp     .Lp3_i

.Lp3_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section        .note.GNU-stack,"",@progbits
