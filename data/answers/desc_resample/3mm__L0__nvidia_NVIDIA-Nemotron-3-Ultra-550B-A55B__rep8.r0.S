.globl mm3
.type mm3, @function
mm3:
    /* 
     * void mm3(long ni, long nj, long nk, long nl, long nm,
     *          double *E, const double *A, const double *B,
     *          double *F, const double *C, const double *D,
     *          double *G)
     *
     * Registers (System V AMD64 ABI):
     * rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
     * r9  = E
     * Stack: 8(rsp)=A, 16(rsp)=B, 24(rsp)=F, 32(rsp)=C, 40(rsp)=D, 48(rsp)=G
     *
     * We use the optimized loop order i, k, j for all three multiplications
     * to enable contiguous vector loads/stores. AVX2 (256-bit, 4 doubles) is used.
     */

    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments into registers */
    movq    8(%rsp), %r10      /* A */
    movq    16(%rsp), %r11     /* B */
    movq    24(%rsp), %r12     /* F (will be used as scratch for second mult) */
    movq    32(%rsp), %r13     /* C */
    movq    40(%rsp), %r14     /* D */
    movq    48(%rsp), %r15     /* G */

    /* r9 = E, rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm */

    /* Set up zero vector in ymm0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* ================================================================
     * 1) Compute E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
     *    Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1 step 4)
     *    E initialized to zero.
     * ================================================================ */

    /* Zero E (ni * nj doubles) */
    movq    %rdi, %rbp         /* ni */
    testq   %rbp, %rbp
    jz      .L_after_zero_E
    movq    %rsi, %rbx         /* nj */
    movq    %r9, %rax          /* E base */
.L_zero_E_outer:
    testq   %rbx, %rbx
    jz      .L_zero_E_outer_next
    movq    %rbx, %rcx
    shrq    $2, %rcx           /* nj/4 */
    testq   %rcx, %rcx
    jz      .L_zero_E_rem
.L_zero_E_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .L_zero_E_vec
.L_zero_E_rem:
    andq    $3, %rbx
    jz      .L_zero_E_outer_next
.L_zero_E_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rbx
    jnz     .L_zero_E_scalar
.L_zero_E_outer_next:
    decq    %rbp
    jnz     .L_zero_E_outer
.L_after_zero_E:

    /* Main multiplication E = A * B */
    movq    %rdi, %rbp         /* ni */
    testq   %rbp, %rbp
    jz      .L_after_E_mult
    movq    %rdx, %r12         /* nk */
    movq    %rsi, %r13         /* nj */
    movq    %r10, %r14         /* A */
    movq    %r11, %r15         /* B */
    movq    %r9, %r8           /* E (will be reused as base pointer) */

.L_E_i_loop:
    movq    %r12, %rcx         /* nk */
    testq   %rcx, %rcx
    jz      .L_E_i_next
    movq    %r14, %rax         /* A row base for this i */
    /* A[i*nk] = A + i*nk */
    /* We'll compute A row base incrementally */
.L_E_k_loop:
    /* Load scalar a = A[i*nk + k] */
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1  /* broadcast a to all 4 lanes */

    /* B row base = B + k*nj */
    movq    %r15, %rbx
    movq    %r8, %rdx          /* E row base = E + i*nj */
    movq    %r13, %rsi         /* nj */
    shrq    $2, %rsi           /* nj/4 */
    testq   %rsi, %rsi
    jz      .L_E_k_rem
.L_E_j_vec:
    vmovupd (%rbx), %ymm2      /* load 4 doubles from B */
    vmovupd (%rdx), %ymm3      /* load 4 doubles from E */
    vfmadd231pd %ymm1, %ymm2, %ymm3  /* E += a * B */
    vmovupd %ymm3, (%rdx)      /* store back to E */
    addq    $32, %rbx
    addq    $32, %rdx
    decq    %rsi
    jnz     .L_E_j_vec
.L_E_k_rem:
    /* remainder j (nj % 4) */
    movq    %r13, %rsi
    andq    $3, %rsi
    jz      .L_E_k_next
.L_E_j_scalar:
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rbx
    addq    $8, %rdx
    decq    %rsi
    jnz     .L_E_j_scalar
.L_E_k_next:
    addq    $8, %rax           /* next A element */
    decq    %rcx
    jnz     .L_E_k_loop
.L_E_i_next:
    /* Advance A row base by nk*8, E row base by nj*8 */
    addq    %r12, %r14         /* A += nk (in elements) */
    leaq    (%r8,%r13,8), %r8  /* E += nj*8 */
    decq    %rbp
    jnz     .L_E_i_loop
.L_after_E_mult:

    /* ================================================================
     * 2) Compute F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
     *    Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
     *    F initialized to zero.
     * ================================================================ */

    /* Zero F (nj * nl doubles) */
    movq    %rsi, %rbp         /* nj */
    testq   %rbp, %rbp
    jz      .L_after_zero_F
    movq    %rcx, %rbx         /* nl */
    movq    %r12, %rax         /* F base */
.L_zero_F_outer:
    testq   %rbx, %rbx
    jz      .L_zero_F_outer_next
    movq    %rbx, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .L_zero_F_rem
.L_zero_F_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .L_zero_F_vec
.L_zero_F_rem:
    andq    $3, %rbx
    jz      .L_zero_F_outer_next
.L_zero_F_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rbx
    jnz     .L_zero_F_scalar
.L_zero_F_outer_next:
    decq    %rbp
    jnz     .L_zero_F_outer
.L_after_zero_F:

    /* Main multiplication F = C * D */
    movq    %rsi, %rbp         /* nj */
    testq   %rbp, %rbp
    jz      .L_after_F_mult
    movq    %r8, %r12          /* nm */
    movq    %rcx, %r13         /* nl */
    movq    %r13, %r14         /* C */
    movq    %r14, %r15         /* D */
    movq    %r12, %r8          /* F (reuse r8 as F base) */

.L_F_i_loop:
    movq    %r12, %rcx         /* nm */
    testq   %rcx, %rcx
    jz      .L_F_i_next
    movq    %r14, %rax         /* C row base */
.L_F_k_loop:
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %r15, %rbx         /* D row base = D + k*nl */
    movq    %r8, %rdx          /* F row base = F + i*nl */
    movq    %r13, %rsi         /* nl */
    shrq    $2, %rsi
    testq   %rsi, %rsi
    jz      .L_F_k_rem
.L_F_j_vec:
    vmovupd (%rbx), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rbx
    addq    $32, %rdx
    decq    %rsi
    jnz     .L_F_j_vec
.L_F_k_rem:
    movq    %r13, %rsi
    andq    $3, %rsi
    jz      .L_F_k_next
.L_F_j_scalar:
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rbx
    addq    $8, %rdx
    decq    %rsi
    jnz     .L_F_j_scalar
.L_F_k_next:
    addq    $8, %rax
    decq    %rcx
    jnz     .L_F_k_loop
.L_F_i_next:
    addq    %r12, %r14         /* C += nm */
    leaq    (%r8,%r13,8), %r8  /* F += nl*8 */
    decq    %rbp
    jnz     .L_F_i_loop
.L_after_F_mult:

    /* ================================================================
     * 3) Compute G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
     *    Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
     *    G initialized to zero.
     * ================================================================ */

    /* Zero G (ni * nl doubles) */
    movq    %rdi, %rbp         /* ni */
    testq   %rbp, %rbp
    jz      .L_after_zero_G
    movq    %rcx, %rbx         /* nl */
    movq    %r15, %rax         /* G base */
.L_zero_G_outer:
    testq   %rbx, %rbx
    jz      .L_zero_G_outer_next
    movq    %rbx, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .L_zero_G_rem
.L_zero_G_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .L_zero_G_vec
.L_zero_G_rem:
    andq    $3, %rbx
    jz      .L_zero_G_outer_next
.L_zero_G_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rbx
    jnz     .L_zero_G_scalar
.L_zero_G_outer_next:
    decq    %rbp
    jnz     .L_zero_G_outer
.L_after_zero_G:

    /* Main multiplication G = E * F */
    movq    %rdi, %rbp         /* ni */
    testq   %rbp, %rbp
    jz      .L_after_G_mult
    movq    %rsi, %r12         /* nj */
    movq    %rcx, %r13         /* nl */
    movq    %r9, %r14          /* E */
    movq    %r12, %r15         /* F */
    movq    %r15, %r8          /* G (reuse r8 as G base) */

.L_G_i_loop:
    movq    %r12, %rcx         /* nj */
    testq   %rcx, %rcx
    jz      .L_G_i_next
    movq    %r14, %rax         /* E row base */
.L_G_k_loop:
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %r15, %rbx         /* F row base = F + k*nl */
    movq    %r8, %rdx          /* G row base = G + i*nl */
    movq    %r13, %rsi         /* nl */
    shrq    $2, %rsi
    testq   %rsi, %rsi
    jz      .L_G_k_rem
.L_G_j_vec:
    vmovupd (%rbx), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rbx
    addq    $32, %rdx
    decq    %rsi
    jnz     .L_G_j_vec
.L_G_k_rem:
    movq    %r13, %rsi
    andq    $3, %rsi
    jz      .L_G_k_next
.L_G_j_scalar:
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rbx
    addq    $8, %rdx
    decq    %rsi
    jnz     .L_G_j_scalar
.L_G_k_next:
    addq    $8, %rax
    decq    %rcx
    jnz     .L_G_k_loop
.L_G_i_next:
    leaq    (%r14,%r12,8), %r14  /* E += nj*8 */
    leaq    (%r8,%r13,8), %r8    /* G += nl*8 */
    decq    %rbp
    jnz     .L_G_i_loop
.L_after_G_mult:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

.size mm3, .-mm3
