/*
 * GEMM: C = alpha * A * B + beta * C
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 *  Row-major layout:  A [ni x nk], B [nk x nj], C [ni x nj]
 *  No aliasing among A, B, C.  ni,nj,nk >= 1.
 *
 *  x86-64 / AT&T syntax / System V ABI
 *  Uses AVX (256-bit YMM) for the inner product.
 *  No external calls, no AVX-512.
 */

        .section .text
        .balign 32
        .globl  gemm
        .type   gemm,@function

gemm:
        /* ------------------------------------------------------------
         * Register mapping (System V AMD64 ABI)
         * ------------------------------------------------------------
         * RDI  = ni      (rows of A / C)
         * RSI  = nj      (cols of B / C)
         * RDX  = nk      (cols of A / rows of B)
         * RCX  = alpha   (double)  -> passed in XMM0
         * R8   = beta    (double)  -> passed in XMM1
         * R9   = C       (double *)
         * stack 8(%rsp)  = A     (double *)  [after pushing RBP]
         * stack 16(%rsp) = B     (double *)  [after pushing RBP]
         * ------------------------------------------------------------ */

        /* ---- Prologue ------------------------------------------------ */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- Preserve incoming pointer arguments --------------------- */
        movq    %rdi, %r15        /* r15 = ni */
        movq    %rsi, %r14        /* r14 = nj */
        movq    %rdx, %r13        /* r13 = nk */
        vmovsd  %xmm0, %xmm13     /* xmm13 = alpha */
        vmovsd  %xmm1, %xmm14     /* xmm14 = beta  */
        movq    %r9, %r12         /* r12 = C (6th arg in R9) */
        movq    16(%rbp), %r11    /* r11 = A (7th arg on stack at 16(%rbp)) */
        movq    24(%rbp), %r10    /* r10 = B (8th arg on stack at 24(%rbp)) */

        /* ---- Constants ---------------------------------------------- */
        vbroadcastsd %xmm13, %ymm13       /* ymm13 = [alpha,alpha,alpha,alpha] */
        vbroadcastsd %xmm14, %ymm14       /* ymm14 = [beta ,beta ,beta ,beta ] */

        /* ==== Outer loop over i (rows of A / C) ==== */
        xorq    %rax, %rax                /* i = 0 */
.L_outer_i:
        cmpq    %r15, %rax
        jge     .L_done_i

        /* ---- Prefetch next row of A (software prefetch distance = 1 row) */
        leaq    1(%rax), %rdi
        cmpq    %r15, %rdi
        jge     .L_no_prefetch_A
        prefetcht0  (%r11,%rdi,8)         /* A[(i+1)*nk]  (first element) */
.L_no_prefetch_A:

        /* base pointer for current row of C: C + i*nj */
        imulq   %r14, %rax, %rdi          /* rdi = i*nj */
        leaq    (%r12,%rdi,8), %rdi       /* rdi = &C[i*nj] */

        /* base pointer for current row of A: A + i*nk */
        imulq   %r13, %rax, %rsi          /* rsi = i*nk */
        leaq    (%r11,%rsi,8), %rsi       /* rsi = &A[i*nk] */

        /* ==== Inner loop over j (columns of B / C) ==== */
        xorq    %rbx, %rbx                /* j = 0 */
.L_inner_j:
        cmpq    %r14, %rbx
        jge     .L_done_j

        /* Process 4 columns at a time with AVX (YMM = 4 doubles) */
        movq    %rbx, %rcx
        andq    $~3, %rcx                 /* rcx = j & ~3 (vector-aligned start) */
        cmpq    %rcx, %rbx
        jne     .L_scalar_j               /* if j not multiple of 4 -> scalar */

        /* ---- Check if at least 4 columns remain ---- */
        leaq    4(%rbx), %rdx
        cmpq    %r14, %rdx
        jg      .L_scalar_j               /* fewer than 4 left -> scalar */

        /* ---- Vectorised 4-wide dot product ---- */
        vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = accumulator = 0 */

        xorq    %r8, %r8                  /* k = 0 */
.L_k_loop_vec:
        cmpq    %r13, %r8
        jge     .L_k_done_vec

        /* Load 4 elements of B (row k, columns j..j+3) */
        /* B is row-major: B[k*nj + j] */
        imulq   %r14, %r8, %r9            /* r9 = k*nj */
        leaq    (%r10,%r9,8), %r9         /* r9 = &B[k*nj] */
        addq    %rbx, %r9                 /* r9 = &B[k*nj + j] */
        vmovupd (%r9), %ymm1              /* load 4 doubles from B */

        /* Broadcast A[i*nk + k] */
        vbroadcastsd (%rsi,%r8,8), %ymm2  /* ymm2 = [A_ik, A_ik, A_ik, A_ik] */

        /* FMA: acc += A_ik * B_kj */
        vfmadd231pd %ymm1, %ymm2, %ymm0   /* ymm0 += ymm2 * ymm1 */

        incq    %r8
        jmp     .L_k_loop_vec
.L_k_done_vec:

        /* Load current C[i*nj + j] (4 elements) */
        vmovupd (%rdi,%rbx,8), %ymm1

        /* C = alpha*acc + beta*C */
        vmulpd  %ymm13, %ymm0, %ymm0      /* alpha * acc */
        vmulpd  %ymm14, %ymm1, %ymm1      /* beta  * C_old */
        vaddpd  %ymm1, %ymm0, %ymm0       /* result */

        /* Store back */
        vmovupd %ymm0, (%rdi,%rbx,8)

        addq    $4, %rbx
        jmp     .L_inner_j

.L_scalar_j:
        /* ---- Scalar fallback for single column j ---- */
        vxorpd  %xmm0, %xmm0, %xmm0       /* scalar accumulator */

        xorq    %r8, %r8                  /* k = 0 */
.L_k_loop_scl:
        cmpq    %r13, %r8
        jge     .L_k_done_scl

        /* A[i*nk + k] */
        vmovsd  (%rsi,%r8,8), %xmm1

        /* B[k*nj + j] */
        imulq   %r14, %r8, %r9            /* r9 = k*nj */
        leaq    (%r10,%r9,8), %r9         /* r9 = &B[k*nj] */
        addq    %rbx, %r9                 /* r9 = &B[k*nj + j] */
        vmovsd  (%r9), %xmm2

        /* acc += A_ik * B_kj */
        vfmadd231sd %xmm1, %xmm2, %xmm0

        incq    %r8
        jmp     .L_k_loop_scl
.L_k_done_scl:

        /* C[i*nj + j] = alpha*acc + beta*C_old */
        vmovsd  (%rdi,%rbx,8), %xmm1      /* C_old */
        vmulsd  %xmm13, %xmm0, %xmm0      /* alpha*acc (xmm13[0]=alpha) */
        vmulsd  %xmm14, %xmm1, %xmm1      /* beta*C_old */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rbx,8)

        incq    %rbx
        jmp     .L_inner_j

.L_done_j:
        incq    %rax
        jmp     .L_outer_i

.L_done_i:
        /* ---- Epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemm, .-gemm
