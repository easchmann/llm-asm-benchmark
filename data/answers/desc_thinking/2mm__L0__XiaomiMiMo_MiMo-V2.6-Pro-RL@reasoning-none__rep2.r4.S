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

    /* Broadcast alpha / beta to ymm for use in the vectorized kernel.
       Since it isn't two registers, just re-broadcast each time from memory. */

    /* ============================================================
       PASS 1:  tmp = alpha * (A * B)
       For each i, for each j: scalar dot product of A row i with B col j.
       The k loop is fully vectorized over k using one ymm accumulator.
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

    /*
     * Accumulators: use 4 ymm accumulators, 4 doubles each -> 16-way unroll.
     * acc0..acc3 in ymm4..ymm7  (vector partial sums).
     * Then reduce with one lm loop followed by scalar tail.
     */
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

    /* Precompute offset for column j's base in B */
    movq 48(%rsp), %r10            /* B base */
    /* For each k, address of B[k][j] = r10 + 8*(k*nj + j).  */

    /* Vector phase: k in [0, nk-16), step 16.  Each step loads 4 ymm of A
       contiguous, and 16 doubles of column j in 4 pieces (via 4 ymm reads
       that are each non-contiguous — we broadcast one double at a time).
       To keep it simple and still fast, we do 4 doubles per iteration with
       4 broadcast multiplies; total 4-wide unroll. */

    /* Use a simpler vectorized unrolled-by-4 scalar k-loop. */
    vxorpd %ymm0, %ymm0, %ymm0     /* acc vector (unused; we do scalar below) */
    /* too complicated — use 4 scalar accumulators (xmm) instead. */

    /* Reset: scalar unrolled 4x with xmm registers. */
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9

    xorq %rdx, %rdx                /* k = 0 */
    movq %r12, %rsi
    andq $-4, %rsi                 /* k4 = nk & ~3 */
    testq %rsi, %rsi
    jle P1_ktail

P1_kvec:
    /* A[i][k..k+3] are contiguous: load as ymm into xmm0 */
    vmovapd (%r9,%rdx,8), %xmm0    /* 4 consecutive A values (we'll use 4 xmm lanes) */
    /* Split xmm0 into 4 individual floats? Simpler: 4 scalar loads. */
    vmovsd 0(%r9,%rdx,8),  %xmm1
    vmovsd 8(%r9,%rdx,8),  %xmm10
    vmovsd 16(%r9,%rdx,8), %xmm11
    vmovsd 24(%r9,%rdx,8), %xmm12

    /* Offsets for B column j at rows k..k+3 */
    movq %rdx, %rax
    imulq %rbp, %rax               /* k*nj */
    addq %rcx, %rax                /* k*nj + j */
    /* B[k][j] at 8*rax, B[k+1][j] at 8*(rax+nj), etc. */
    movq 48(%rsp), %r10
    vmovsd 0(%r10,%rax,8),                    %xmm13
    vmovsd 0(%r10,%rax,8),                    %xmm13   /* placeholder */
    /* Compute real offsets: */
    vmovsd (%r10,%rax,8), %xmm13
    /* Better: compute nj-stride address directly: */
    /* We have rax = k*nj + j.  B[k][j] = *(r10 + 8*rax).  B[k+1][j] = *(r10 + 8*(rax+nj)). */
    movq %rax, %r11
    shlq $3, %r11                  /* r11 = 8*(k*nj+j) */
    addq %r10, %r11                /* r11 = &B[k][j] */

    /* Multiply-and-accumulate 4 scalar values. */
    movsd (%r11), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    movsd (%r11,%rbp,8), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm3

    movsd (%r11,%rbp,8), %xmm13     /* same as before? NO: need 2*rbp stride. */
    /* Redo cleanly with computed pointers: */
    /* Row k+2 offset = 2*nj*8 ; row k+3 = 3*nj*8 */
    movq %rbp, %rax
    shlq $4, %rax                    /* 2*nj*8 */
    movsd (%r11,%rax,8), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm8

    movq %rbp, %rax
    imulq $24, %rax                  /* 3*nj*8 */
    movsd (%r11,%rax,8), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm9

    addq $4, %rdx
    cmpq %rsi, %rdx
    jl  P1_kvec

P1_ktail:
    /* Scalar tail k in [nk & ~3, nk) */
    movq %r12, %rsi
    andq $-4, %rsi                  /* start of tail */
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
       Same structure: for each i, for each j, scalar dot of tmp row i
       with C column j, using unrolled 4x k loop.
       ============================================================ */
    xorq %rbx, %rbx                /* i = 0 */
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

    xorq %rcx, %rcx                /* j = 0 */
P2_j_loop:
    cmpq %r12, %rcx
    jge P2_j_end

    /* D[i][j] *= beta */
    movsd 80(%rsp), %xmm1          /* beta */
    movsd (%r11,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0

    /* sum over k of tmp[i][k]*C[k][j] */
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9

    movq %rbp, %rsi                /* nj = k bound */
    movq 56(%rsp), %r10            /* C base */
    movq %r12, %r13                /* nl for C stride */

    xorq %rdx, %rdx                /* k */
    movq %rsi, %rax
    andq $-4, %rax
    testq %rax, %rax
    jle P2_ktail

P2_kvec:
    /* C[k][j] pointer setup: 8*(k*nl + j) from C base. */
    movq %rdx, %rdi
    imulq %r13, %rdi
    addq %rcx, %rdi                /* k*nl + j */
    movq %rdi, %rsi
    shlq $3, %rsi
    addq %r10, %rsi                /* &C[k][j] */

    /* Accumulate 4 products */
    movsd 0(%r8,%rdx,8), %xmm1     /* tmp[i][k] */
    movsd (%rsi), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm2

    movsd 8(%r8,%rdx,8), %xmm1
    movsd (%rsi,%r13,8), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm3

    movsd 16(%r8,%rdx,8), %xmm1
    movq %r13, %rax
    shlq $4, %rax                  /* 2*nl*8 */
    movsd (%rsi,%rax,8), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm8

    movsd 24(%r8,%rdx,8), %xmm1
    movq %r13, %rax
    imulq $24, %rax                /* 3*nl*8 */
    movsd (%rsi,%rax,8), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm9

    /* Preserve rsi (k*nl+j) count */
    movq %rbp, %rsi
    /* remapped: use rdx loop */
    addq $4, %rdx
    movq %rbp, %rsi
    movq %rsi, %rax
    andq $-4, %rax
    cmpq %rax, %rdx
    jl  P2_kvec

P2_ktail:
    movq %rbp, %rsi
    andq $-4, %rsi
P2_ktail_loop:
    cmpq %rbp, %rsi
    jge P2_ktail_done

    movq %rsi, %rdi
    imulq %r13, %rdi
    addq %rcx, %rdi
    movq 56(%rsp), %r10
    movsd (%r10,%rdi,8), %xmm13    /* C[k][j] */
    movsd (%r8,%rsi,8), %xmm1      /* tmp[i][k] */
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
