.section .text
.globl mm3
.type mm3, @function
mm3:
    /* --- Prologue & Argument Home Space --- */
    pushq   %rbx                    /* Save callee-saved RBX */
    subq    $96, %rsp               /* 96-byte frame for 12 arguments (16-byte aligned) */

    /* Register arguments (first 6) */
    movq    %rdi, 0(%rsp)           /* ni  */
    movq    %rsi, 8(%rsp)           /* nj  */
    movq    %rdx, 16(%rsp)          /* nk  */
    movq    %rcx, 24(%rsp)          /* nl  */
    movq    %r8,  32(%rsp)          /* nm  */
    movq    %r9,  40(%rsp)          /* E   */

    /* Stack arguments (7-12) -- offsets from RSP after 'sub' */
    movq    112(%rsp), %rax; movq %rax, 48(%rsp)   /* A */
    movq    120(%rsp), %rax; movq %rax, 56(%rsp)   /* B */
    movq    128(%rsp), %rax; movq %rax, 64(%rsp)   /* F */
    movq    136(%rsp), %rax; movq %rax, 72(%rsp)   /* C */
    movq    144(%rsp), %rax; movq %rax, 80(%rsp)   /* D */
    movq    152(%rsp), %rax; movq %rax, 88(%rsp)   /* G */

    /* ================================================================
     * Matmul 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
     * ================================================================ */
    movq    0(%rsp),   %rdi         /* ni  -> outer loop counter */
    movq    8(%rsp),   %rsi         /* nj  -> inner dimension (cols) */
    movq    16(%rsp),  %rdx         /* nk  -> middle dimension */
    movq    40(%rsp),  %rcx         /* E   -> result row pointer */
    movq    48(%rsp),  %r8          /* A   -> left matrix row pointer */
    movq    56(%rsp),  %r11         /* B   -> right matrix base pointer */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = lda = nk * 8 */

.Lmm1_outer:
    /* --- Reload B_base (clobbered by inner loop counter) --- */
    movq    56(%rsp), %r11

    /* --- Zero current row of E (RCX) --- */
    movq    %rsi, %r9               /* nj */
    shrq    $2, %r9                 /* nvec = nj / 4 */
    testq   %r9, %r9
    jz      .Lmm1_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r10              /* dest pointer */
.Lmm1_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %r9
    jnz     .Lmm1_zero_vec
.Lmm1_zero_scl:
    movq    %rsi, %r9
    andq    $3, %r9                 /* rem = nj % 4 */
    testq   %r9, %r9
    jz      .Lmm1_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm1_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %r9
    jnz     .Lmm1_zero_scl_loop

    /* --- Middle loop over k (0..nk-1) --- */
.Lmm1_middle_init:
    movq    16(%rsp), %rax          /* nk -> k_counter */
    movq    %r8, %r9                /* A_elem_ptr = A_row_ptr */
    movq    %r11, %r10              /* B_row_ptr = B_base */

.Lmm1_middle:
    vbroadcastsd (%r9), %ymm1       /* Broadcast A[i,k] */

    /* --- Vectorized inner loop over j (step 4) --- */
    movq    %rsi, %r11              /* nj */
    shrq    $2, %r11                /* nvec */
    testq   %r11, %r11
    jz      .Lmm1_inner_scl
.Lmm1_inner_vec:
    vmovupd (%r10), %ymm2           /* Load B[k, j:j+4] */
    vmovupd (%rcx), %ymm3           /* Load E[i, j:j+4] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* Multiply by broadcast A[i,k] */
    vaddpd  %ymm2, %ymm3, %ymm3     /* Accumulate */
    vmovupd %ymm3, (%rcx)           /* Store E[i, j:j+4] */
    addq    $32, %r10               /* B_row_ptr += 4*8 */
    addq    $32, %rcx               /* E_row_ptr += 4*8 */
    decq    %r11
    jnz     .Lmm1_inner_vec

    /* --- Scalar remainder for inner loop --- */
.Lmm1_inner_scl:
    movq    %rsi, %r11
    andq    $3, %r11                /* rem */
    testq   %r11, %r11
    jz      .Lmm1_next_k
.Lmm1_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq    $8, %r10
    addq    $8, %rcx
    decq    %r11
    jnz     .Lmm1_inner_scl_loop

    /* --- Advance to next k --- */
.Lmm1_next_k:
    addq    $8, %r9                 /* A_elem_ptr += 8 */
    /* B_row_ptr (R10) and E_row_ptr (RCX) already at next row start */
    decq    %rax                    /* k_counter-- */
    jnz     .Lmm1_middle

    /* --- Advance to next i --- */
    /* E_row_ptr (RCX) already at next row start */
    addq    %rbx, %r8               /* A_row_ptr += lda */
    decq    %rdi                    /* ni-- */
    jnz     .Lmm1_outer


    /* ================================================================
     * Matmul 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
     * ================================================================ */
    movq    8(%rsp),  %rdi          /* nj  -> rows */
    movq    24(%rsp), %rsi          /* nl  -> cols */
    movq    32(%rsp), %rdx          /* nm  -> middle */
    movq    64(%rsp), %rcx          /* F   -> result row ptr */
    movq    72(%rsp), %r8           /* C   -> left row ptr */
    movq    80(%rsp), %r11          /* D   -> right base ptr */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = ldc = nm * 8 */

.Lmm2_outer:
    movq    80(%rsp), %r11          /* Reload D_base */

    /* Zero row of F */
    movq    %rsi, %r9
    shrq    $2, %r9
    testq   %r9, %r9
    jz      .Lmm2_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r10
.Lmm2_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %r9
    jnz     .Lmm2_zero_vec
.Lmm2_zero_scl:
    movq    %rsi, %r9
    andq    $3, %r9
    testq   %r9, %r9
    jz      .Lmm2_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm2_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %r9
    jnz     .Lmm2_zero_scl_loop

.Lmm2_middle_init:
    movq    32(%rsp), %rax          /* nm -> k_counter */
    movq    %r8, %r9                /* C_elem_ptr */
    movq    %r11, %r10              /* D_row_ptr */

.Lmm2_middle:
    vbroadcastsd (%r9), %ymm1

    movq    %rsi, %r11              /* nl */
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .Lmm2_inner_scl
.Lmm2_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $32, %r10
    addq    $32, %rcx
    decq    %r11
    jnz     .Lmm2_inner_vec

.Lmm2_inner_scl:
    movq    %rsi, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Lmm2_next_k
.Lmm2_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq    $8, %r10
    addq    $8, %rcx
    decq    %r11
    jnz     .Lmm2_inner_scl_loop

.Lmm2_next_k:
    addq    $8, %r9
    decq    %rax
    jnz     .Lmm2_middle

    addq    %rbx, %r8               /* C_row_ptr += ldc */
    decq    %rdi                    /* nj-- */
    jnz     .Lmm2_outer


    /* ================================================================
     * Matmul 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
     * ================================================================ */
    movq    0(%rsp),  %rdi          /* ni  -> rows */
    movq    24(%rsp), %rsi          /* nl  -> cols */
    movq    8(%rsp),  %rdx          /* nj  -> middle */
    movq    88(%rsp), %rcx          /* G   -> result row ptr */
    movq    40(%rsp), %r8           /* E   -> left row ptr */
    movq    64(%rsp), %r11          /* F   -> right base ptr */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = lde = nj * 8 */

.Lmm3_outer:
    movq    64(%rsp), %r11          /* Reload F_base */

    /* Zero row of G */
    movq    %rsi, %r9
    shrq    $2, %r9
    testq   %r9, %r9
    jz      .Lmm3_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r10
.Lmm3_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %r9
    jnz     .Lmm3_zero_vec
.Lmm3_zero_scl:
    movq    %rsi, %r9
    andq    $3, %r9
    testq   %r9, %r9
    jz      .Lmm3_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm3_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %r9
    jnz     .Lmm3_zero_scl_loop

.Lmm3_middle_init:
    movq    8(%rsp), %rax           /* nj -> k_counter */
    movq    %r8, %r9                /* E_elem_ptr */
    movq    %r11, %r10              /* F_row_ptr */

.Lmm3_middle:
    vbroadcastsd (%r9), %ymm1

    movq    %rsi, %r11              /* nl */
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .Lmm3_inner_scl
.Lmm3_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $32, %r10
    addq    $32, %rcx
    decq    %r11
    jnz     .Lmm3_inner_vec

.Lmm3_inner_scl:
    movq    %rsi, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Lmm3_next_k
.Lmm3_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq    $8, %r10
    addq    $8, %rcx
    decq    %r11
    jnz     .Lmm3_inner_scl_loop

.Lmm3_next_k:
    addq    $8, %r9
    decq    %rax
    jnz     .Lmm3_middle

    addq    %rbx, %r8               /* E_row_ptr += lde */
    decq    %rdi                    /* ni-- */
    jnz     .Lmm3_outer


    /* --- Epilogue --- */
    addq    $96, %rsp
    popq    %rbx
    ret

.size mm3, .-mm3
