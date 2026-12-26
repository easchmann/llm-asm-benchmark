/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D);
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T), SSE2/AVX/AVX2 only.
 *
 * Pass 1:  tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j]        (vectorized over j)
 * Pass 2:  D[i,l]   = beta*D[i,l] + sum_k tmp[i,k] * C[k,l]  (vectorized over l)
 *
 * Operation (and therefore rounding) order matches the C source exactly:
 * scalar mul `alpha*A` first, then mul-add per k in increasing order,
 * no FMA.
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /*  after 6 pushes the stack arguments are at
            56(%rsp) = B,  64(%rsp) = C,  72(%rsp) = D            */

        movq    %rdi, %rbx          /* rbx = ni  */
        movq    %rsi, %rbp          /* rbp = nj  */
        movq    %rdx, %r12          /* r12 = nk  */
        movq    %rcx, %r13          /* r13 = nl  */
        movq    %r9,  %r14          /* r14 = A   */
        movq    %r8,  %r15          /* r15 = tmp */

        /* xmm0 = alpha, xmm1 = beta (never overwritten) */

        /* ================= Pass 1:  tmp = alpha*A*B ================= */

        movq    %rbx, %rax          /* i counter = ni (ni >= 1) */
        movq    %r14, %r8           /* A row cursor  */
        movq    %r15, %rsi          /* tmp row cursor */
.Lp1_i:
        movq    56(%rsp), %r10      /* B column cursor (row 0) */
        movq    %rbp, %rcx
        shrq    $2, %rcx            /* nb = nj >> 2 */
        testq   %rcx, %rcx
        jz      .Lp1_tail_check

.Lp1_jb:
        movq    %r8, %r9            /* walk through A row */
        movq    %r10, %r11          /* walk through B rows */
        vxorpd  %ymm4, %ymm4, %ymm4 /* acc = +0.0 (4 lanes) */
        movq    %r12, %rdx          /* k counter = nk (nk >= 1) */
.Lp1_k:
        vmulsd  (%r9), %xmm0, %xmm2         /* s = alpha * A[i,k] */
        vbroadcastsd %xmm2, %ymm2
        vmovupd (%r11), %ymm3               /* B[k, 4j..4j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        addq    $8, %r9
        leaq    (%r11,%rbp,8), %r11         /* next row of B (stride nj) */
        decq    %rdx
        jnz     .Lp1_k
        vmovupd %ymm4, (%rsi)               /* tmp[i, 4j..4j+3] */
        addq    $32, %rsi
        addq    $32, %r10
        decq    %rcx
        jnz     .Lp1_jb

.Lp1_tail_check:
        movq    %rbp, %rdi
        andq    $3, %rdi                    /* nt = nj & 3 */
        testq   %rdi, %rdi
        jz      .Lp1_next_i

.Lp1_tail:
        movq    %r8, %r9
        movq    %r10, %r11
        vxorpd  %xmm4, %xmm4, %xmm4         /* acc = +0.0 */
        movq    %r12, %rdx
.Lp1_kt:
        vmulsd  (%r9), %xmm0, %xmm2         /* s = alpha * A[i,k] */
        vmulsd  (%r11), %xmm2, %xmm3        /* s * B[k,j] */
        vaddsd  %xmm3, %xmm4, %xmm4
        addq    $8, %r9
        leaq    (%r11,%rbp,8), %r11
        decq    %rdx
        jnz     .Lp1_kt
        vmovsd  %xmm4, (%rsi)               /* tmp[i,j] */
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rdi
        jnz     .Lp1_tail

.Lp1_next_i:
        /* rsi already points at the next tmp row */
        leaq    (%r8,%r12,8), %r8           /* next row of A */
        decq    %rax
        jnz     .Lp1_i

        /* ================= Pass 2:  D = beta*D + tmp*C ================= */

        movq    %rbx, %rax                  /* i counter = ni */
        movq    72(%rsp), %rsi              /* D row cursor */
        movq    %r15, %r8                   /* tmp row cursor */
.Lp2_i:
        movq    64(%rsp), %r10              /* C column cursor (row 0) */
        movq    %r13, %rcx
        shrq    $2, %rcx                    /* nl >> 2 */
        testq   %rcx, %rcx
        jz      .Lp2_tail_check

.Lp2_lb:
        vbroadcastsd %xmm1, %ymm2           /* beta */
        vmovupd (%rsi), %ymm3               /* D[i, 4l..4l+3] */
        vmulpd  %ymm2, %ymm3, %ymm4         /* D *= beta */
        movq    %r8, %r9                    /* walk tmp[i,k] */
        movq    %r10, %r11                  /* walk C rows */
        movq    %rbp, %rdx                  /* k counter = nj (nj >= 1) */
.Lp2_k:
        vbroadcastsd (%r9), %ymm2           /* tmp[i,k] */
        vmovupd (%r11), %ymm3               /* C[k, 4l..4l+3] */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        addq    $8, %r9
        leaq    (%r11,%r13,8), %r11         /* next row of C (stride nl) */
        decq    %rdx
        jnz     .Lp2_k
        vmovupd %ymm4, (%rsi)
        addq    $32, %rsi
        addq    $32, %r10
        decq    %rcx
        jnz     .Lp2_lb

.Lp2_tail_check:
        movq    %r13, %rdi
        andq    $3, %rdi                    /* nt = nl & 3 */
        testq   %rdi, %rdi
        jz      .Lp2_next_i

.Lp2_tail:
        vmovsd  (%rsi), %xmm4               /* D[i,l] */
        vmulsd  %xmm1, %xmm4, %xmm4         /* D *= beta */
        movq    %r8, %r9
        movq    %r10, %r11
        movq    %rbp, %rdx
.Lp2_kt:
        vmovsd  (%r9), %xmm2                /* tmp[i,k] */
        vmovsd  (%r11), %xmm3               /* C[k,l] */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        addq    $8, %r9
        leaq    (%r11,%r13,8), %r11
        decq    %rdx
        jnz     .Lp2_kt
        vmovsd  %xmm4, (%rsi)
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rdi
        jnz     .Lp2_tail

.Lp2_next_i:
        /* rsi already points at the next D row */
        leaq    (%r8,%rbp,8), %r8           /* next tmp row */
        decq    %rax
        jnz     .Lp2_i

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
