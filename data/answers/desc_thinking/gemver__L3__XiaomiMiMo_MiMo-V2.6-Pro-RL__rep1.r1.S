/*
 *  void gemver(long n, double alpha, double beta,
 *              double *A,
 *              const double *u1, const double *v1,
 *              const double *u2, const double *v2,
 *              double *w, double *x,
 *              const double *y, const double *z);
 *
 *  System V AMD64 ABI at function entry:
 *      rdi  = n,  xmm0 = alpha,  xmm1 = beta
 *      rsi  = A,  rdx = u1,  rcx = v1,  r8 = u2,  r9 = v2
 *      8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
 *
 *  Prologue moves rsp by 5 pushes (40 B) + 16 B = 56 B, therefore inside:
 *      w = 64(%rsp), x = 72(%rsp), y = 80(%rsp), z = 88(%rsp)
 *      alpha = (%rsp), beta = 8(%rsp)
 *
 *  (1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *  (2) x[j]    += beta * sum_i A[i][j]*y[i] ; then x[j] += z[j]
 *  (3) w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 *  A is row-major, n >= 1.  Only SSE2/AVX/AVX2, no calls, no AVX-512.
 */
    .text
    .p2align 4
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r12              /* r12 = n                */
    movq    %rsi, %r13              /* r13 = A base           */
    vmovsd  %xmm0, (%rsp)           /* alpha                  */
    vmovsd  %xmm1, 8(%rsp)          /* beta                   */
    movq    %r12, %r15
    shlq    $3, %r15                /* r15 = 8*n row stride   */

    testq   %r12, %r12
    jle     .Lepilogue

/* =====================================================================
 * Pass 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ===================================================================== */
    movq    %r13, %rsi              /* A row pointer          */
    movq    %r12, %rdi              /* row counter            */
.Lp1_row:
    vbroadcastsd (%rdx), %ymm2      /* u1[i] x 4              */
    vbroadcastsd (%r8),  %ymm3      /* u2[i] x 4              */

    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $2, %r10                /* 4-element block count  */
    jz      .Lp1_tail
.Lp1_vec:
    vmovupd (%rsi,%rax), %ymm0      /* A[i][j]                */
    vmovupd (%rcx,%rax), %ymm4      /* v1[j]                  */
    vmulpd  %ymm2, %ymm4, %ymm4     /* u1[i]*v1[j]            */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd (%r9,%rax),  %ymm5      /* v2[j]                  */
    vmulpd  %ymm3, %ymm5, %ymm5     /* u2[i]*v2[j]            */
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax)
    addq    $32, %rax
    decq    %r10
    jnz     .Lp1_vec
.Lp1_tail:
    movq    %r12, %r10
    andq    $3, %r10                /* n & 3 leftover elems   */
    jz      .Lp1_next
.Lp1_scal:
    vmovsd  (%rsi,%rax), %xmm0
    vmovsd  (%rcx,%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r9,%rax),  %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .Lp1_scal
.Lp1_next:
    addq    %r15, %rsi              /* next row of A          */
    addq    $8, %rdx                /* u1++                   */
    addq    $8, %r8                 /* u2++                   */
    decq    %rdi
    jnz     .Lp1_row

/* =====================================================================
 * Pass 2a:  x[j] += beta * A[i][j] * y[i]   (accumulated over rows i)
 * ===================================================================== */
    movq    72(%rsp), %rcx          /* x base                 */
    movq    80(%rsp), %rdx          /* y pointer (grows)      */
    movq    %r13, %rsi              /* A row pointer          */
    movq    %r12, %rdi              /* row counter            */
.Lp2_row:
    vbroadcastsd 8(%rsp), %ymm3     /* beta x 4               */
    vbroadcastsd (%rdx),  %ymm2     /* y[i] x 4               */

    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $2, %r10
    jz      .Lp2_tail
.Lp2_vec:
    vmovupd (%rsi,%rax), %ymm0      /* A[i][j]                */
    vmulpd  %ymm3, %ymm0, %ymm0     /* beta * A[i][j]         */
    vmulpd  %ymm2, %ymm0, %ymm0     /* beta*A[i][j]*y[i]      */
    vmovupd (%rcx,%rax), %ymm1      /* x[j]                   */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax)
    addq    $32, %rax
    decq    %r10
    jnz     .Lp2_vec
.Lp2_tail:
    movq    %r12, %r10
    andq    $3, %r10
    jz      .Lp2_next
.Lp2_scal:
    vmovsd  (%rsi,%rax), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .Lp2_scal
.Lp2_next:
    addq    %r15, %rsi              /* next row of A          */
    addq    $8, %rdx                /* y++                    */
    decq    %rdi
    jnz     .Lp2_row

/* =====================================================================
 * Pass 2b:  x[j] += z[j]
 * ===================================================================== */
    movq    72(%rsp), %rcx          /* x base                 */
    movq    88(%rsp), %rbx          /* z base                 */
    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $2, %r10
    jz      .Lp2z_tail
.Lp2z_vec:
    vmovupd (%rcx,%rax), %ymm0
    vmovupd (%rbx,%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    addq    $32, %rax
    decq    %r10
    jnz     .Lp2z_vec
.Lp2z_tail:
    movq    %r12, %r10
    andq    $3, %r10
    jz      .Lp2z_done
.Lp2z_scal:
    vmovsd  (%rcx,%rax), %xmm0
    vmovsd  (%rbx,%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .Lp2z_scal
.Lp2z_done:

/* =====================================================================
 * Pass 3:  w[i] += alpha * sum_j A[i][j] * x[j]
 * ===================================================================== */
    movq    72(%rsp), %rcx          /* x base                 */
    movq    64(%rsp), %r14          /* w pointer (grows)      */
    movq    %r13, %rsi              /* A row pointer          */
    movq    %r12, %rdi              /* row counter            */
.Lp3_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax
    movq    %r12, %r10
    shrq    $3, %r10                /* 8-element block count  */
    jz      .Lp3_sum
.Lp3_vec:
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rcx,%rax), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi,%rax), %ymm4
    vmovupd 32(%rcx,%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %rax
    decq    %r10
    jnz     .Lp3_vec
.Lp3_sum:
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm0, %xmm1, %xmm1
    vhaddpd     %xmm1, %xmm1, %xmm1

    movq    %r12, %r10
    andq    $7, %r10                /* n & 7 leftover elems   */
    jz      .Lp3_store
.Lp3_scal:
    vmovsd  (%rsi,%rax), %xmm2
    vmulsd  (%rcx,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rax
    decq    %r10
    jnz     .Lp3_scal
.Lp3_store:
    vmulsd  (%rsp), %xmm1, %xmm1    /* alpha * dot            */
    vaddsd  (%r14), %xmm1, %xmm1    /* w[i] += ...            */
    vmovsd  %xmm1, (%r14)
    addq    $8, %r14                /* w++                    */
    addq    %r15, %rsi              /* next row of A          */
    decq    %rdi
    jnz     .Lp3_row

/* ===================================================================== */
.Lepilogue:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
