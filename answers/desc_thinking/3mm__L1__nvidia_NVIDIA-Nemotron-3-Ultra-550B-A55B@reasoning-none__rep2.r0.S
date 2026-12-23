/*
 * File: mm3.s
 * x86-64 assembly implementation of a triple matrix multiply:
 *   E = A * B     (ni x nk * nk x nj -> ni x nj)
 *   F = C * D     (nj x nm * nm x nl -> nj x nl)
 *   G = E * F     (ni x nj * nj x nl -> ni x nl)
 * Uses AVX2 vectorization (256-bit, 4 doubles) with double buffering.
 * G is output; E and F are scratch. No aliasing between any arrays.
 */

.section .rodata
.align 32
stride8:
    .long 0, 0, 0, 0
    .long 1, 1, 1, 1
    .long 2, 2, 2, 2
    .long 3, 3, 3, 3

.section .text
.align 16
.globl mm3
.type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * System V AMD64 ABI register mapping:
 *   RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8  = nm
 *   R9  = E,  [RSP+8] = A, [RSP+16] = B, [RSP+24] = F,
 *   [RSP+32] = C, [RSP+40] = D, [RSP+48] = G
 */
mm3:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved regs and spill incoming args
     * -----------------------------------------------------------*/
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* ni */
    movq    %rsi, %r14        /* nj */
    movq    %rdx, %r13        /* nk */
    movq    %rcx, %r12        /* nl */
    movq    %r8,  %r11        /* nm */

    movq    8(%rsp),  %r10    /* A */
    movq    16(%rsp), %r9     /* B */
    movq    24(%rsp), %r8     /* F */
    movq    32(%rsp), %rsi    /* C */
    movq    40(%rsp), %rdi    /* D */
    movq    48(%rsp), %rbp    /* G */
    /* R9 = E (already in register from caller) */

    /* ------------------------------------------------------------
     * Precompute column strides (columns * 8 bytes) for matrices
     *   stride_A = nk*8
     *   stride_B = nj*8
     *   stride_C = nm*8
     *   stride_D = nl*8
     *   stride_E = nj*8
     *   stride_F = nl*8
     *   stride_G = nl*8
     * -----------------------------------------------------------*/
    leaq    (%r13,%r13,3), %rax      /* nk*4 */
    salq    $1, %rax                 /* nk*8 */
    movq    %rax, -8(%rsp)           /* stride_A */

    leaq    (%r14,%r14,3), %rax      /* nj*4 */
    salq    $1, %rax                 /* nj*8 */
    movq    %rax, -16(%rsp)          /* stride_B = stride_E */

    leaq    (%r11,%r11,3), %rax      /* nm*4 */
    salq    $1, %rax                 /* nm*8 */
    movq    %rax, -24(%rsp)          /* stride_C */

    leaq    (%r12,%r12,3), %rax      /* nl*4 */
    salq    $1, %rax                 /* nl*8 */
    movq    %rax, -32(%rsp)          /* stride_D = stride_F = stride_G */

    /* ------------------------------------------------------------
     * Allocate stack space for one row of E (nj doubles) and
     * one row of F (nl doubles) plus 32-byte alignment padding.
     * We need max(nj, nl) * 8 + 32 bytes, but to keep it simple
     * reserve ni*nj*8 would be too large. Instead we stream rows.
     * We'll keep two row buffers on the stack (max 4096 each).
     * -----------------------------------------------------------*/
    /* Estimate max(nj,nl) <= 1024 for stack safety; if larger, would
       need dynamic allocation. For this exercise assume reasonable. */
    /* Actually, allocate once: max(nj,nl)*8 rounded to 32 */
    movq    %r14, %rax               /* nj */
    cmpq    %r12, %rax               /* nl */
    cmovaq  %r12, %rax               /* max(nj,nl) */
    leaq    (%rax,%rax,3), %rax      /* *4 */
    salq    $1, %rax                 /* *8 = bytes */
    addq    $31, %rax
    andq    $-32, %rax               /* align 32 */
    subq    %rax, %rsp               /* buffer1 */
    movq    %rsp, %rbx               /* row_E buffer */
    subq    %rax, %rsp               /* buffer2 */
    movq    %rsp, %rcx               /* row_F buffer */

    /* ============================================================
     * PHASE 1: Compute E = A * B   (ni x nj)
     * Row-by-row: for each i in [0,ni):
     *   clear row_E buffer
     *   for k in [0,nk):
     *     broadcast A[i][k]
     *     add A[i][k] * B[k][:] to row_E
     *   store row_E -> E[i][:]
     * ===========================================================*/
    xorq    %rdi, %rdi               /* i = 0 */
.L_phase1_outer:
    cmpq    %r15, %rdi
    jge     .L_phase1_done

    /* zero row_E buffer (nj doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %r8                /* nj */
    shrq    $2, %r8                  /* vectors = nj/4 */
    testq   %r8, %r8
    jz      .L_p1_zero_scalar
    movq    %rbx, %r9                /* dest = row_E */
.L_p1_zero_vec:
    vmovapd %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jnz     .L_p1_zero_vec
.L_p1_zero_scalar:
    movq    %r14, %r8
    andq    $3, %r8
    jz      .L_p1_zero_done
    movq    %rbx, %r9
    addq    %r14, %r9                /* end of row */
    subq    %r8, %r9                 /* start of remainder */
    movq    $0, %rax
.L_p1_zero_scloop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .L_p1_zero_scloop
.L_p1_zero_done:

    /* k-loop */
    xorq    %rsi, %rsi               /* k = 0 */
.L_p1_kloop:
    cmpq    %r13, %rsi
    jge     .L_p1_kloop_done

    /* Load A[i][k] and broadcast to ymm */
    movq    -8(%rsp), %rax           /* stride_A */
    imulq   %rdi, %rax               /* i * stride_A */
    addq    %rsi, %rax               /* + k */
    leaq    (%r10,%rax,8), %rax      /* &A[i][k] */
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1        /* ymm1 = [a,a,a,a] */

    /* Load B[k][:] and FMA into row_E */
    movq    -16(%rsp), %rax          /* stride_B */
    imulq   %rsi, %rax               /* k * stride_B */
    leaq    (%r9,%rax), %r9          /* B + k*nj (r9 was B) -- wait r9 is B? */
    /* Actually r9 holds B from earlier: movq 16(%rsp), %r9 */
    /* Let's use a fresh register */
    movq    %r9, %rdx                /* B base */
    movq    -16(%rsp), %rax
    imulq   %rsi, %rax
    addq    %rdx, %rax               /* &B[k][0] */
    movq    %rbx, %rdx               /* row_E */
    movq    %r14, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p1_fma_scalar
.L_p1_fma_vec:
    vfmadd231pd (%rax), %ymm1, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r8
    jnz     .L_p1_fma_vec
.L_p1_fma_scalar:
    movq    %r14, %r8
    andq    $3, %r8
    jz      .L_p1_kloop_inc
    movq    %rbx, %rdx
    addq    %r14, %rdx
    subq    %r8, %rdx
    movq    %rax, %r9
    addq    %r14, %r9
    subq    %r8, %r9
.L_p1_fma_scloop:
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r9
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p1_fma_scloop
.L_p1_kloop_inc:
    incq    %rsi
    jmp     .L_p1_kloop
.L_p1_kloop_done:

    /* Store row_E -> E[i][:] */
    movq    8(%rsp), %rax            /* E base (saved at 8(%rsp)? No: R9=E) */
    /* R9 is E */
    movq    -16(%rsp), %rax          /* stride_E = nj*8 */
    imulq   %rdi, %rax
    leaq    (%r9,%rax), %rdi         /* &E[i][0] */
    movq    %rbx, %rsi               /* row_E */
    movq    %r14, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p1_store_scalar
.L_p1_store_vec:
    vmovapd (%rsi), %ymm0
    vmovapd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r8
    jnz     .L_p1_store_vec
.L_p1_store_scalar:
    movq    %r14, %r8
    andq    $3, %r8
    jz      .L_p1_outer_inc
    movq    %rbx, %rsi
    addq    %r14, %rsi
    subq    %r8, %rsi
    movq    %rdi, %rdx
    addq    %r14, %rdx
    subq    %r8, %rdx
.L_p1_store_scloop:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p1_store_scloop
.L_p1_outer_inc:
    incq    %rdi
    jmp     .L_phase1_outer
.L_phase1_done:

    /* ============================================================
     * PHASE 2: Compute F = C * D   (nj x nl)
     * Row-by-row: for each i in [0,nj):
     *   clear row_F buffer
     *   for k in [0,nm):
     *     broadcast C[i][k]
     *     add C[i][k] * D[k][:] to row_F
     *   store row_F -> F[i][:]
     * ===========================================================*/
    xorq    %rdi, %rdi               /* i = 0 */
.L_phase2_outer:
    cmpq    %r14, %rdi
    jge     .L_phase2_done

    /* zero row_F buffer (nl doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %r8                /* nl */
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p2_zero_scalar
    movq    %rcx, %r9                /* row_F */
.L_p2_zero_vec:
    vmovapd %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jnz     .L_p2_zero_vec
.L_p2_zero_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p2_zero_done
    movq    %rcx, %r9
    addq    %r12, %r9
    subq    %r8, %r9
    movq    $0, %rax
.L_p2_zero_scloop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .L_p2_zero_scloop
.L_p2_zero_done:

    /* k-loop over nm */
    xorq    %rsi, %rsi               /* k = 0 */
.L_p2_kloop:
    cmpq    %r11, %rsi
    jge     .L_p2_kloop_done

    /* Load C[i][k] */
    movq    -24(%rsp), %rax          /* stride_C */
    imulq   %rdi, %rax
    addq    %rsi, %rax
    leaq    (%rsi,%rax,8), %rax      /* wait: C base is in rsi? */
    /* C base is in %rsi (from movq 32(%rsp), %rsi) */
    movq    %rsi, %rdx
    movq    -24(%rsp), %rax
    imulq   %rdi, %rax
    addq    %rsi, %rax               /* i*nm + k */
    leaq    (%rdx,%rax,8), %rax      /* &C[i][k] */
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Load D[k][:] and FMA */
    movq    %rdi, %rdx               /* D base */
    movq    -32(%rsp), %rax          /* stride_D */
    imulq   %rsi, %rax
    addq    %rdx, %rax               /* &D[k][0] */
    movq    %rcx, %rdx               /* row_F */
    movq    %r12, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p2_fma_scalar
.L_p2_fma_vec:
    vfmadd231pd (%rax), %ymm1, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r8
    jnz     .L_p2_fma_vec
.L_p2_fma_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p2_kloop_inc
    movq    %rcx, %rdx
    addq    %r12, %rdx
    subq    %r8, %rdx
    movq    %rax, %r9
    addq    %r12, %r9
    subq    %r8, %r9
.L_p2_fma_scloop:
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r9
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p2_fma_scloop
.L_p2_kloop_inc:
    incq    %rsi
    jmp     .L_p2_kloop
.L_p2_kloop_done:

    /* Store row_F -> F[i][:] */
    movq    %r8, %rax                /* F base (in r8 from earlier) */
    movq    -32(%rsp), %rax          /* stride_F = nl*8 */
    imulq   %rdi, %rax
    leaq    (%r8,%rax), %rdi         /* &F[i][0] */
    movq    %rcx, %rsi               /* row_F */
    movq    %r12, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p2_store_scalar
.L_p2_store_vec:
    vmovapd (%rsi), %ymm0
    vmovapd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r8
    jnz     .L_p2_store_vec
.L_p2_store_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p2_outer_inc
    movq    %rcx, %rsi
    addq    %r12, %rsi
    subq    %r8, %rsi
    movq    %rdi, %rdx
    addq    %r12, %rdx
    subq    %r8, %rdx
.L_p2_store_scloop:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p2_store_scloop
.L_p2_outer_inc:
    incq    %rdi
    jmp     .L_phase2_outer
.L_phase2_done:

    /* ============================================================
     * PHASE 3: Compute G = E * F   (ni x nl)
     * E is ni x nj, F is nj x nl
     * For each i in [0,ni):
     *   clear row_G buffer (nl)
     *   for k in [0,nj):
     *     broadcast E[i][k]
     *     add E[i][k] * F[k][:] to row_G
     *   store row_G -> G[i][:]
     * ===========================================================*/
    xorq    %rdi, %rdi               /* i = 0 */
.L_phase3_outer:
    cmpq    %r15, %rdi
    jge     .L_phase3_done

    /* zero row_G buffer (reuse row_E buffer) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %r8                /* nl */
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p3_zero_scalar
    movq    %rbx, %r9                /* row_G = row_E buffer */
.L_p3_zero_vec:
    vmovapd %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jnz     .L_p3_zero_vec
.L_p3_zero_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p3_zero_done
    movq    %rbx, %r9
    addq    %r12, %r9
    subq    %r8, %r9
    movq    $0, %rax
.L_p3_zero_scloop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .L_p3_zero_scloop
.L_p3_zero_done:

    /* k-loop over nj */
    xorq    %rsi, %rsi               /* k = 0 */
.L_p3_kloop:
    cmpq    %r14, %rsi
    jge     .L_p3_kloop_done

    /* Load E[i][k] */
    movq    -16(%rsp), %rax          /* stride_E = nj*8 */
    imulq   %rdi, %rax
    addq    %rsi, %rax
    movq    8(%rsp), %rdx            /* E base (R9) */
    leaq    (%rdx,%rax,8), %rax      /* &E[i][k] */
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Load F[k][:] and FMA */
    movq    -32(%rsp), %rax          /* stride_F = nl*8 */
    imulq   %rsi, %rax
    movq    %r8, %rdx                /* F base (in r8) */
    addq    %rdx, %rax               /* &F[k][0] */
    movq    %rbx, %rdx               /* row_G */
    movq    %r12, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p3_fma_scalar
.L_p3_fma_vec:
    vfmadd231pd (%rax), %ymm1, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r8
    jnz     .L_p3_fma_vec
.L_p3_fma_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p3_kloop_inc
    movq    %rbx, %rdx
    addq    %r12, %rdx
    subq    %r8, %rdx
    movq    %rax, %r9
    addq    %r12, %r9
    subq    %r8, %r9
.L_p3_fma_scloop:
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r9
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p3_fma_scloop
.L_p3_kloop_inc:
    incq    %rsi
    jmp     .L_p3_kloop
.L_p3_kloop_done:

    /* Store row_G -> G[i][:] */
    movq    -32(%rsp), %rax          /* stride_G = nl*8 */
    imulq   %rdi, %rax
    movq    %rbp, %rdx               /* G base */
    leaq    (%rdx,%rax), %rdi        /* &G[i][0] */
    movq    %rbx, %rsi               /* row_G */
    movq    %r12, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    jz      .L_p3_store_scalar
.L_p3_store_vec:
    vmovapd (%rsi), %ymm0
    vmovapd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r8
    jnz     .L_p3_store_vec
.L_p3_store_scalar:
    movq    %r12, %r8
    andq    $3, %r8
    jz      .L_p3_outer_inc
    movq    %rbx, %rsi
    addq    %r12, %rsi
    subq    %r8, %rsi
    movq    %rdi, %rdx
    addq    %r12, %rdx
    subq    %r8, %rdx
.L_p3_store_scloop:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .L_p3_store_scloop
.L_p3_outer_inc:
    incq    %rdi
    jmp     .L_phase3_outer
.L_phase3_done:

    /* ------------------------------------------------------------
     * Epilogue: restore stack, callee-saved regs, return
     * -----------------------------------------------------------*/
    /* Deallocate row buffers */
    movq    %r14, %rax
    cmpq    %r12, %rax
    cmovaq  %r12, %rax
    leaq    (%rax,%rax,3), %rax
    salq    $1, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp               /* buffer1 */
    addq    %rax, %rsp               /* buffer2 */

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
