/*
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
 *
 * Each loop has a vector body working on 4 elements plus a scalar tail
 * driven by an exact remaining-elements counter (no mixed accumulation).
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp                 /* 0(%rsp)=alpha  8(%rsp)=beta */

        movsd   %xmm0, 0(%rsp)            /* alpha */
        movsd   %xmm1, 8(%rsp)            /* beta  */

        movq    %rdi, %r14                /* n */
        movq    %rsi, %r15                /* A */
        movq    80(%rsp), %rbx            /* w */
        movq    88(%rsp), %rbp            /* x */
        movq    96(%rsp), %r12            /* y */
        movq    104(%rsp), %r13           /* z */

/* ------------------------------------------------------------------ */
/*  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]                      */
/* ------------------------------------------------------------------ */
        movq    %r15, %rsi                /* row pointer            */
        movq    %r14, %rax
        imulq   %r14, %rax                /* n*n                    */
        leaq    (%r15,%rax,8), %r11       /* one past A             */
.L1row:
        cmpq    %r11, %rsi
        jae     .L1done
        vbroadcastsd (%rdx), %ymm6        /* u1[i]                  */
        vbroadcastsd (%r8),  %ymm7        /* u2[i]                  */
        movq    %rcx, %rdi                /* &v1[0]                 */
        movq    %r9,  %rax                /* &v2[0]                 */
        movq    %r14, %r10                /* j counter              */
.L1vec:
        cmpq    $4, %r10
        jb      .L1rest
        vmovupd (%rdi), %ymm2             /* v1[j..j+3]             */
        vmulpd  %ymm6, %ymm2, %ymm2       /* u1[i]*v1               */
        vmovupd (%rax), %ymm3             /* v2[j..j+3]             */
        vmulpd  %ymm7, %ymm3, %ymm3       /* u2[i]*v2               */
        vmovupd (%rsi), %ymm4             /* A[i][j..j+3]           */
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)
        addq    $32, %rdi
        addq    $32, %rax
        addq    $32, %rsi
        subq    $4, %r10
        jmp     .L1vec
.L1rest:
        testq   %r10, %r10
        jz      .L1next
.L1sca:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm6, %xmm2, %xmm2
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm7, %xmm3, %xmm3
        vmovsd  (%rsi), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)
        addq    $8, %rdi
        addq    $8, %rax
        addq    $8, %rsi
        decq    %r10
        jnz     .L1sca
.L1next:
        addq    $8, %rdx                  /* u1[i+1]                */
        addq    $8, %r8                   /* u2[i+1]                */
        jmp     .L1row
.L1done:

/* ------------------------------------------------------------------ */
/*  x[i] = x[i] + beta * sum_j A[j][i]*y[j]   (columns of A)          */
/*  then x[i] = x[i] + z[i]                                            */
/* ------------------------------------------------------------------ */
        xorl    %esi, %esi                /* i0 = 0                 */
.L2blk:
        movq    %r14, %r10
        subq    %rsi, %r10                /* columns left           */
        cmpq    $4, %r10
        jb      .L2tail
        vxorpd  %ymm4, %ymm4, %ymm4       /* 4 column accumulators  */
        leaq    (%r15,%rsi,8), %rdi       /* &A[0][i0]              */
        movq    %r12, %rax                /* &y[0]                  */
        movq    %r14, %r10                /* j = rows               */
.L2row:
        vbroadcastsd (%rax), %ymm5        /* y[j]                   */
        vmovupd (%rdi), %ymm2             /* A[j][i0..i0+3]         */
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        leaq    (%rdi,%r14,8), %rdi       /* next row               */
        addq    $8, %rax                  /* y++                    */
        decq    %r10
        jnz     .L2row
        vbroadcastsd 8(%rsp), %ymm5       /* beta                   */
        vmulpd  %ymm5, %ymm4, %ymm4
        leaq    (%rbp,%rsi,8), %rdi       /* &x[i0]                 */
        leaq    (%r13,%rsi,8), %rax       /* &z[i0]                 */
        vaddpd  (%rdi), %ymm4, %ymm4      /* x + beta*sum           */
        vaddpd  (%rax), %ymm4, %ymm4      /*         + z            */
        vmovupd %ymm4, (%rdi)
        addq    $4, %rsi
        jmp     .L2blk
.L2tail:
.L2sca:
        testq   %r10, %r10                /* single columns left    */
        jz      .L2done
        vxorpd  %xmm4, %xmm4, %xmm4
        leaq    (%r15,%rsi,8), %rdi       /* &A[0][i]               */
        movq    %r12, %rax                /* &y[0]                  */
        movq    %r14, %r11
.L2srow:
        vmovsd  (%rdi), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        leaq    (%rdi,%r14,8), %rdi
        addq    $8, %rax
        decq    %r11
        jnz     .L2srow
        vmulsd  8(%rsp), %xmm4, %xmm4     /* beta * sum             */
        vaddsd  (%rbp,%rsi,8), %xmm4, %xmm4  /* x[i] + ...          */
        vaddsd  (%r13,%rsi,8), %xmm4, %xmm4  /*      + z[i]         */
        vmovsd  %xmm4, (%rbp,%rsi,8)
        incq    %rsi
        decq    %r10
        jmp     .L2sca
.L2done:

/* ------------------------------------------------------------------ */
/*  w[i] = w[i] + alpha * sum_j A[i][j] * x[j]                         */
/* ------------------------------------------------------------------ */
        vbroadcastsd 0(%rsp), %ymm8       /* alpha                  */
        movq    %r15, %rdi                /* row pointer            */
        movq    %rbx, %rax                /* &w[0]                  */
        movq    %r14, %r10                /* rows left              */
.L4row:
        testq   %r10, %r10
        jz      .L4done
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm7, %xmm7, %xmm7       /* scalar tail accumulator*/
        movq    %rdi, %rsi                /* row cursor             */
        movq    %rbp, %rdx                /* x cursor               */
        movq    %r14, %r11                /* j left                 */
.L4vec:
        cmpq    $4, %r11
        jb      .L4rest
        vmovupd (%rsi), %ymm2             /* A[i][j..j+3]           */
        vmulpd  (%rdx), %ymm2, %ymm2      /* * x[j..j+3]            */
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r11
        jmp     .L4vec
.L4rest:
        testq   %r11, %r11
        jz      .L4red
.L4sca:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r11
        jnz     .L4sca
.L4red:
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4       /* full sum in low lane   */
        vaddsd  %xmm7, %xmm4, %xmm4       /* plus scalar tail       */
        vmulsd  %xmm8, %xmm4, %xmm4       /* alpha * sum            */
        vaddsd  (%rax), %xmm4, %xmm4      /* w[i] + ...             */
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax                  /* w++                    */
        leaq    (%rdi,%r14,8), %rdi       /* next row               */
        decq    %r10
        jmp     .L4row
.L4done:

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
