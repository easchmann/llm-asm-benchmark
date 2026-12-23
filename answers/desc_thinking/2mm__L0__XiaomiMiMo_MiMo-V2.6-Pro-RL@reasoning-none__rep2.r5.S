/*
 * mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *     double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 *   tmp[i][j] = alpha * Σ_k A[i][k] * B[k][j]
 *   D[i][j]   = beta  * D[i][j] + Σ_k tmp[i][k] * C[k][j]
 *
 * Row-major storage; tmp is scratch. All sizes >= 1. No two arrays overlap.
 *
 * System V: rdi,rsi,rdx,rcx = ni,nj,nk,nl; xmm0,xmm1 = alpha,beta;
 *            r8,r9 = tmp,A ; 8(%rsp),16(%rsp),24(%rsp) on entry = B,C,D.
 */

.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $104, %rsp              /* 48 (pushes) + 104 = 152 -> rsp+152 = orig 8, ok */

    /* Spill arguments */
    movq %rdi, 0(%rsp)           /* ni */
    movq %rsi, 8(%rsp)           /* nj */
    movq %rdx, 16(%rsp)          /* nk */
    movq %rcx, 24(%rsp)          /* nl */
    movq %r8, 32(%rsp)           /* tmp */
    movq %r9, 40(%rsp)           /* A  */
    movq 160(%rsp), %rax         /* B  (orig 8 -> now 8+152=160) */
    movq %rax, 48(%rsp)
    movq 168(%rsp), %rax         /* C  */
    movq %rax, 56(%rsp)
    movq 176(%rsp), %rax         /* D  */
    movq %rax, 64(%rsp)
    vmovsd %xmm0, 72(%rsp)       /* alpha */
    vmovsd %xmm1, 80(%rsp)       /* beta  */

    /* ============================================================
       PASS 1:  tmp = alpha * (A * B)
       For each i, for each j: scalar dot product of A row i with B col j.
       The k loop is vectorized over k using vector accumulators.
       ============================================================ */
    xorq %rbx, %rbx                /* i = 0 */
P1_i_loop:
    movq 0(%rsp), %r15
    cmpq %r15, %rbx
    jge P1_i_end

    /* r9 = &A[i][0] */
    movq 16(%rsp), %r12            /* nk */
    movq 40(%rsp), %r9
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r9,%rax,8), %r9

    /* r8 = &tmp[i][0] */
    movq 32(%rsp), %r8
    movq 8(%rsp), %rbp             /* nj */
    movq %rbx, %rax
    imulq %rbp, %rax
    leaq (%r8,%rax,8), %r8

    xorq %rcx, %rcx                /* j = 0 */
P1_j_loop:
    cmpq %rbp, %rcx
    jge P1_j_end

    /* Acc: 8 scalar xmm accumulators (xmm2..xmm15 used as 4 accum + temp) */
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9

    /* Compute &B[k][j] base: r11 = B + 8*(0*nj + j) = B + 8j */
    movq 48(%rsp), %r10            /* B base */
    movq %r10, %r11
    leaq (%r11,%rcx,8), %r11       /* &B[0][j] */
    /* Row stride in bytes: 8*nj */
    movq %rbp, %r14
    shlq $3, %r14                  /* 8*nj = byte stride of B rows */

    xorq %rdx, %rdx                /* k = 0 */
    movq %r12, %rsi
    andq $-4, %rsi                 /* k4 = nk & ~3 */
    testq %rsi, %rsi
    jle P1_ktail

P1_kvec:
    /* A[i][k..k+3] are contiguous */
    vmovsd 0(%r9,%rdx,8),  %xmm1
    vmovsd 8(%r9,%rdx,8),  %xmm10
    vmovsd 16(%r9,%rdx,8), %xmm11
    vmovsd 24(%r9,%rdx,8), %xmm12

    /* B[k][j], B[k+1][j], ...: r11 + k*8*nj */
    movq %rdx, %rax
    imulq %r14, %rax                /* k * 8*nj */
    leaq (%r11,%rax), %r11
    /* Hmm — this modifies r11; instead save offset */

    /* Actually don't modify r11 — use temp */
    /* undo: move back */
    /* Better: compute offset per-iteration without touching r11 */

    /* Reset r11 (it was modified). Reconstruct from stack. */
    /* We'll just use r10 + ... instead. */

    /* &B[k][j] = r10 + 8*(k*nj + j) */
    movq %rdx, %rax
    imulq %rbp, %rax               /* k*nj */
    addq %rcx, %rax                /* k*nj + j */
    /* B[k][j] = 8*rax + r10 */
    movsd 0(%r10,%rax,8), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    movsd (%r10,%rax,8), %xmm13
    /* B[k+1][j] = 8*(k*nj+j) + 8*nj = 8*( (k+1)*nj + j ) */
    /* offset in bytes from r10: 8*rax + 8*nj */
    movq %r14, %r11
    movsd (%r10,%rax,8), %xmm13
    addq %r14, %r11
    /* r11 = byte offset of B[k+1][j] */
    /* Load and accumulate */
    /* Actually load B[k+1][j] */
    movq %rax, %r13
    imulq $8, %r13                  /* byte offset of B[k][j] */
    addq %r14, %r13                 /* byte offset of B[k+1][j] */
    /* Load B[k+1][j] */
    movq %rax, %r13
    imulq $8, %r13
    movsd (%r10,%rax,8), %xmm13
    addq %r14, %r13
    movsd (%r10,%r13), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm3

    /* B[k+2][j] = byte offset 8*rax + 2*8*nj */
    movq %rax, %r13
    imulq $8, %r13
    addq %r14, %r13
    addq %r14, %r13
    movsd (%r10,%r13), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm8

    /* B[k+3][j] = byte offset 8*rax + 3*8*nj */
    movq %rax, %r13
    imulq $8, %r13
    addq %r14, %r13
    addq %r14, %r13
    addq %r14, %r13
    movsd (%r10,%r13), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm9

    addq $4, %rdx
    cmpq %rsi, %rdx
    jl  P1_kvec

P1_ktail:
    /* Scalar tail k in [nk & ~3, nk) */
    movq %r12, %rsi
    andq $-4, %rsi
P1_ktail_loop:
    cmpq %r12, %rsi
    jge P1_ktail_done

    movsd (%r9,%rsi,8), %xmm1       /* A[i][k] */
    movq %rsi, %rax
    imulq %rbp, %rax
    addq %rcx, %rax                 /* k*nj + j */
    movq 48(%rsp), %r10
    movsd (%r10,%rax,8), %xmm13     /* B[k][j] */
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    incq %rsi
    jmp P1_ktail_loop
P1_ktail_done:

    /* Reduce: xmm2 + xmm3 + xmm8 + xmm9 -> xmm2, then multiply by alpha */
    addsd %xmm3, %xmm2
    addsd %xmm8, %xmm2
    addsd %xmm9, %xmm2
    movsd 72(%rsp), %xmm1           /* alpha */
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%rcx,8)

    incq %rcx
    jmp P1_j_loop

P1_j_end:
    incq %rbx
    jmp P1_i_loop

P1_i_end:

    /* ============================================================
       PASS 2:  D = beta * D + tmp * C
       ============================================================ */
    xorq %rbx, %rbx
P2_i_loop:
    movq 0(%rsp), %r15
    cmpq %r15, %rbx
    jge P2_i_end

    movq 8(%rsp), %rbp             /* nj */
    movq 24(%rsp), %r12            /* nl */

    /* r8 = &tmp[i][0] */
    movq 32(%rsp), %r8
    movq %rbx, %rax
    imulq %rbp, %rax
    leaq (%r8,%rax,8), %r8

    /* r11 = &D[i][0] */
    movq 64(%rsp), %r11
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r11,%rax,8), %r11

    xorq %rcx, %rcx
P2_j_loop:
    cmpq %r12, %rcx
    jge P2_j_end

    /* D[i][j] *= beta */
    movsd 80(%rsp), %xmm1
    movsd (%r11,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0

    /* sum over k of tmp[i][k]*C[k][j] */
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9

    /* C base */
    movq 56(%rsp), %r10
    /* byte stride of C rows = 8*nl */
    movq %r12, %r13
    shlq $3, %r13                  /* 8*nl */

    xorq %rdx, %rdx
    movq %rbp, %rsi
    andq $-4, %rsi
    testq %rsi, %rsi
    jle P2_ktail

P2_kvec:
    /* tmp[i][k..k+3] */
    movsd 0(%r8,%rdx,8),  %xmm1
    movsd 8(%r8,%rdx,8),  %xmm10
    movsd 16(%r8,%rdx,8), %xmm11
    movsd 24(%r8,%rdx,8), %xmm12

    /* C[k][j] address: r10 + 8*(k*nl + j) */
    movq %rdx, %rax
    imulq %r12, %rax               /* k*nl */
    addq %rcx, %rax                /* k*nl + j */

    movsd 0(%r10,%rax,8), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    /* C[k+1][j]: +8*nl bytes */
    movq %rax, %r9
    imulq $8, %r9
    addq %r13, %r9
    movsd (%r10,%r9), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm3

    /* C[k+2][j]: +16*nl bytes */
    movq %rax, %r9
    imulq $8, %r9
    addq %r13, %r9
    addq %r13, %r9
    movsd (%r10,%r9), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm8

    /* C[k+3][j]: +24*nl bytes */
    movq %rax, %r9
    imulq $8, %r9
    addq %r13, %r9
    addq %r13, %r9
    addq %r13, %r9
    movsd (%r10,%r9), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm9

    addq $4, %rdx
    cmpq %rsi, %rdx
    jl  P2_kvec

P2_ktail:
    movq %rbp, %rsi
    andq $-4, %rsi
P2_ktail_loop:
    cmpq %rbp, %rsi
    jge P2_ktail_done

    movq %rsi, %r9
    imulq %r12, %r9
    addq %rcx, %r9
    movsd (%r10,%r9,8), %xmm13
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    incq %rsi
    jmp P2_ktail_loop
P2_ktail_done:

    addsd %xmm3, %xmm2
    addsd %xmm8, %xmm2
    addsd %xmm9, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r11,%rcx,8)

    incq %rcx
    jmp P2_j_loop

P2_j_end:
    incq %rbx
    jmp P2_i_loop

P2_i_end:

    addq $104, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
