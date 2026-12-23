/*
 * mm2.S — double-precision two-stage matrix product (FDA-style)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j]
 *
 * Row-major layouts: A (ni x nk), B (nk x nj), C (nj x nl),
 *                    tmp (ni x nj), D (ni x nl).
 *
 * Register plan:
 *   r10 = ni, r11 = nj, rbx = nk, rax = nl (phase 2) / A row stride (phase 1)
 *   rdx = tmp/B row stride (nj*8), r12 = stride nl*8 (phase 2) / B (phase 1)
 *   r9 = current A row, r8 = current tmp row, r13 = B runner (p1) / D row (p2)
 *   r14 = C, r15 = scalar runner, rbp/rbp/rsi/rdi/rcx = loop counters
 *   ymm0 = alpha, ymm1 = beta, ymm2/ymm3/ymm4 = temporaries
 *
 * Only AVX/AVX2 instructions (no FMA dependence, no AVX-512).
 */

    .text
    .globl  mm2
    .p2align 4
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    /* Stack frame (rsp = entry_rsp - 64):
       0(%rsp)   : nl
       8(%rsp)   : tmp base pointer (phase 2 restarts at row 0)
       72(%rsp)  : B  (first stack argument = 9th parameter)
       80(%rsp)  : C
       88(%rsp)  : D                                        */
    movq    %rcx, (%rsp)            /* nl */
    movq    %r8, 8(%rsp)            /* save tmp base */

    movq    %rdi, %r10              /* ni */
    movq    %rsi, %r11              /* nj */
    movq    %rdx, %rbx              /* nk */
    movq    72(%rsp), %r12          /* B */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  */

    /* rax = A row stride (nk*8), rdx = tmp/B row stride (nj*8) */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rsi, %rdx
    shlq    $3, %rdx

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    /* r9 walks A row by row, r8 walks tmp row by row               */
    xorl    %ebp, %ebp
.Lp1_i_loop:
    cmpq    %r10, %rbp
    jge     .Lp1_i_end
    xorl    %esi, %esi
.Lp1_j_loop:
    cmpq    %r11, %rsi
    jge     .Lp1_j_end
    movq    %r11, %rcx
    subq    %rsi, %rcx              /* columns remaining */
    cmpq    $4, %rcx
    jl      .Lp1_scalar
    /* Vector: tmp[i][j..j+3] = alpha * sum_k A[i][k] * B[k][j..j+3] */
    leaq    (%r12,%rsi,8), %r13     /* &B[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3     /* accumulator (zeroes full ymm) */
    xorl    %edi, %edi
.Lp1_k_loop:
    cmpq    %rbx, %rdi
    jge     .Lp1_k_end
    vbroadcastsd (%r9,%rdi,8), %ymm2   /* A[i][k] */
    vmovupd    (%r13), %ymm4           /* B[k][j..j+3] */
    vmulpd  %ymm4, %ymm2, %ymm4        /* A[i][k] * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %rdx, %r13
    incq    %rdi
    jmp     .Lp1_k_loop
.Lp1_k_end:
    vmulpd  %ymm0, %ymm3, %ymm3     /* * alpha */
    vmovupd %ymm3, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .Lp1_j_loop
.Lp1_scalar:
    /* Scalar tail: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] */
    cmpq    %r11, %rsi
    jge     .Lp1_j_end
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r12,%rsi,8), %r15     /* &B[0][j] */
    xorl    %edi, %edi
.Lp1_ks_loop:
    cmpq    %rbx, %rdi
    jge     .Lp1_ks_end
    movsd   (%r9,%rdi,8), %xmm4     /* A[i][k] */
    mulsd   (%r15), %xmm4           /* * B[k][j] */
    addsd   %xmm4, %xmm3
    addq    %rdx, %r15
    incq    %rdi
    jmp     .Lp1_ks_loop
.Lp1_ks_end:
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rsi,8)
    incq    %rsi
    jmp     .Lp1_scalar
.Lp1_j_end:
    addq    %rax, %r9               /* next A row */
    addq    %rdx, %r8               /* next tmp row */
    incq    %rbp
    jmp     .Lp1_i_loop
.Lp1_i_end:

    /* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    movq    80(%rsp), %r14          /* C */
    movq    88(%rsp), %r13          /* current D row */
    movq    8(%rsp), %r8            /* current tmp row (restart) */
    movq    (%rsp), %rax            /* nl */
    movq    %rax, %r12
    shlq    $3, %r12                /* C/D row stride (nl*8) */

    xorl    %ebp, %ebp
.Lp2_i_loop:
    cmpq    %r10, %rbp
    jge     .Ldone
    xorl    %esi, %esi
.Lp2_j_loop:
    cmpq    %rax, %rsi
    jge     .Lp2_j_end
    movq    %rax, %rcx
    subq    %rsi, %rcx              /* columns remaining */
    cmpq    $4, %rcx
    jl      .Lp2_scalar
    /* Vector: sum_k tmp[i][k] * C[k][j..j+3] */
    leaq    (%r14,%rsi,8), %r15     /* &C[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3     /* sum accumulator */
    xorl    %edi, %edi
.Lp2_k_loop:
    cmpq    %rbx, %rdi
    jge     .Lp2_k_end
    vbroadcastsd (%r8,%rdi,8), %ymm2   /* tmp[i][k] */
    vmovupd    (%r15), %ymm4           /* C[k][j..j+3] */
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %r12, %r15
    incq    %rdi
    jmp     .Lp2_k_loop
.Lp2_k_end:
    vmovupd    (%r13,%rsi,8), %ymm2   /* D[i][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2       /* beta * D */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rsi,8)
    addq    $4, %rsi
    jmp     .Lp2_j_loop
.Lp2_scalar:
    cmpq    %rax, %rsi
    jge     .Lp2_j_end
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r14,%rsi,8), %r15     /* &C[0][j] */
    xorl    %edi, %edi
.Lp2_ks_loop:
    cmpq    %rbx, %rdi
    jge     .Lp2_ks_end
    movsd   (%r8,%rdi,8), %xmm4     /* tmp[i][k] */
    mulsd   (%r15), %xmm4           /* * C[k][j] */
    addsd   %xmm4, %xmm3
    addq    %r12, %r15
    incq    %rdi
    jmp     .Lp2_ks_loop
.Lp2_ks_end:
    movsd   (%r13,%rsi,8), %xmm4    /* D[i][j] */
    mulsd   %xmm1, %xmm4            /* beta * D */
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r13,%rsi,8)
    incq    %rsi
    jmp     .Lp2_scalar
.Lp2_j_end:
    addq    %rdx, %r8               /* next tmp row */
    addq    %r12, %r13              /* next D row */
    incq    %rbp
    jmp     .Lp2_i_loop
.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
