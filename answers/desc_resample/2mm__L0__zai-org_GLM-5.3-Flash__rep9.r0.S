    .text
    .globl mm2
    .type  mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * System V AMD64 arguments:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp, r9 = A,
 *   56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D   (after 6 pushes)
 *
 * tmp = alpha * A * B   (ni x nk * nk x nj -> ni x nj)
 * D    = beta * D + tmp * C   (ni x nj * nj x nl -> ni x nl)
 *
 * Implementation notes:
 *  - Row oriented: for each row of A, accumulate alpha*A[i][k]*Brow_k
 *    into the whole tmp row (4-wide AVX with scalar tail).
 *  - Then for each row, scale D row by beta and accumulate
 *    tmp[i][k]*Crow_k over k (4-wide AVX with scalar tail).
 *  - No calls, no AVX-512, no FMA (plain vmulpd/vaddpd).
 */

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save sizes and pointers in callee-saved registers */
    movq %rdi, %r13                 /* ni */
    movq %rsi, %rbx                 /* nj */
    movq %rdx, %r14                 /* nk */
    movq %rcx, %r15                 /* nl */
    movq %r8,  %r12                 /* tmp base */
    /* %r9 already holds A base */
    movq 56(%rsp), %r10             /* B base */

    /* Broadcast scalars */
    vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha */
    vbroadcastsd %xmm1, %ymm14      /* ymm14 = beta  */

    /* r11 = nj * 8 (byte stride of B rows / length of tmp row) */
    movq %rbx, %r11
    shlq $3, %r11

    /* ------------------------------------------------------------------ */
    /* Part 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]                 */
    /* ------------------------------------------------------------------ */
    movq %r13, %rdi                 /* i = ni down-counter */
.Li1:
    movq %r12, %r8                  /* r8 = current tmp row pointer */

    /* Zero the tmp row */
    movq %rbx, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.Lzv:
    cmpq $4, %rcx
    jl .Lzt
    vmovupd %ymm0, (%r8)
    addq $32, %r8
    subq $4, %rcx
    jmp .Lzv
.Lzt:
    testq %rcx, %rcx
    je .Lzd
.Lzs:
    vmovsd %xmm0, (%r8)
    addq $8, %r8
    decq %rcx
    jne .Lzs
.Lzd:
    /* r8 now points just past the tmp row (start of next tmp row) */

    movq %r14, %rdx                 /* k = nk down-counter */
    movq %r10, %rbp                 /* rbp = current B row pointer */
    movq %r9,  %rax                 /* rax = current A element pointer */
.Lk1:
    /* a = alpha * A[i][k], broadcast to all lanes */
    vmulsd (%rax), %xmm15, %xmm1
    vbroadcastsd %xmm1, %ymm1
    addq $8, %rax

    /* tmp row (r8, offset rsi) += a * B row (rbp, offset rsi) */
    xorl %esi, %esi
.Lj1v:
    cmpq %r11, %rsi
    jae .Lj1t
    vmovupd (%rbp,%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r8,%rsi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rsi)
    addq $32, %rsi
    jmp .Lj1v
.Lj1t:
    cmpq %r11, %rsi
    jae .Lj1d
.Lj1s:
    vmovsd (%rbp,%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r8,%rsi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rsi)
    addq $8, %rsi
    jmp .Lj1s
.Lj1d:
    addq %r11, %rbp                 /* advance to next B row */
    decq %rdx
    jne .Lk1

    /* rax = A row start + nk*8 = start of next A row */
    movq %rax, %r9
    decq %rdi
    jne .Li1

    /* ------------------------------------------------------------------ */
    /* Part 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]        */
    /* ------------------------------------------------------------------ */
    movq 72(%rsp), %r10             /* D base */
    movq 64(%rsp), %r14             /* C base (nk no longer needed) */
    movq %r15, %r11
    shlq $3, %r11                   /* r11 = nl*8 (stride of C rows / len of D row) */

    movq %r13, %rdi                 /* i = ni down-counter */
.Li2:
    movq %r10, %r8                  /* r8 = current D row pointer */
    movq %r12, %rax                 /* rax = current tmp element pointer */

    /* Scale D row by beta */
    movq %r15, %rcx
.Lbv:
    cmpq $4, %rcx
    jl .Lbt
    vmovupd (%r8), %ymm2
    vmulpd %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq $32, %r8
    subq $4, %rcx
    jmp .Lbv
.Lbt:
    testq %rcx, %rcx
    je .Lbd
.Lbs:
    vmovsd (%r8), %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    addq $8, %r8
    decq %rcx
    jne .Lbs
.Lbd:
    subq %r11, %r8                  /* r8 back to D row start */

    movq %rbx, %rdx                 /* k = nj down-counter */
    movq %r14, %rbp                 /* rbp = current C row pointer */
.Lk2:
    /* t = tmp[i][k], broadcast */
    vmovsd (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1
    addq $8, %rax

    /* D row (r8, offset rsi) += t * C row (rbp, offset rsi) */
    xorl %esi, %esi
.Lj2v:
    cmpq %r11, %rsi
    jae .Lj2t
    vmovupd (%rbp,%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r8,%rsi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rsi)
    addq $32, %rsi
    jmp .Lj2v
.Lj2t:
    cmpq %r11, %rsi
    jae .Lj2d
.Lj2s:
    vmovsd (%rbp,%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r8,%rsi), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rsi)
    addq $8, %rsi
    jmp .Lj2s
.Lj2d:
    addq %r11, %rbp                 /* advance to next C row */
    decq %rdx
    jne .Lk2

    /* rax = tmp row start + nj*8 = start of next tmp row */
    movq %rax, %r12
    decq %rdi
    jne .Li2

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2
