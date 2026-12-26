.section .text
.globl mm3
.type mm3, @function
mm3:
    /* --- Prologue & Argument Home Space --- */
    pushq   %rbx                    /* Save callee-saved RBX */
    pushq   %rbp                    /* Save callee-saved RBP for extra register */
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
     * Registers:
     *   RDI = ni (outer loop counter)
     *   RSI = nj (inner dimension)
     *   RDX = nk (middle dimension)
     *   RCX = E_row_start (result row pointer, constant per i)
     *   R8  = A_row_ptr (current row of A)
     *   R9  = A_elem_ptr (current element in A row)
     *   R10 = B_row_ptr (current row of B)
     *   R11 = B_base (base of B)
     *   RBX = lda = nk*8 (stride of A)
     *   RBP = ldb = nj*8 (stride of B, also lde = nj*8)
     * ================================================================ */
    movq    0(%rsp),   %rdi         /* ni */
    movq    8(%rsp),   %rsi         /* nj */
    movq    16(%rsp),  %rdx         /* nk */
    movq    40(%rsp),  %rcx         /* E */
    movq    48(%rsp),  %r8          /* A */
    movq    56(%rsp),  %r11         /* B_base */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = lda = nk*8 */
    movq    %rsi, %rbp
    shlq    $3, %rbp                /* RBP = ldb = lde = nj*8 */

.Lmm1_outer:
    /* Zero current row of E (RCX) */
    movq    %rcx, %r10              /* r10 = dest pointer for zeroing */
    movq    %rsi, %rax
    shrq    $2, %rax                /* nvec = nj/4 */
    testq   %rax, %rax
    jz      .Lmm1_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
.Lmm1_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %rax
    jnz     .Lmm1_zero_vec
.Lmm1_zero_scl:
    movq    %rsi, %rax
    andq    $3, %rax                /* rem = nj%4 */
    testq   %rax, %rax
    jz      .Lmm1_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm1_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lmm1_zero_scl_loop

    /* Middle loop over k (0..nk-1) */
.Lmm1_middle_init:
    movq    16(%rsp), %rax          /* nk -> k_counter */
    movq    %r8, %r9                /* A_elem_ptr = A_row_ptr */
    movq    %r11, %r10              /* B_row_ptr = B_base */

.Lmm1_middle:
    vbroadcastsd (%r9), %ymm1       /* Broadcast A[i,k] */

    /* Vectorized inner loop over j (step 4) */
    movq    %rcx, %rdx              /* rdx = E_row_ptr (start of row) */
    movq    %rsi, %rax
    shrq    $2, %rax                /* nvec */
    testq   %rax, %rax
    jz      .Lmm1_inner_scl
.Lmm1_inner_vec:
    vmovupd (%r10), %ymm2           /* Load B[k, j:j+4] */
    vmovupd (%rdx), %ymm3           /* Load E[i, j:j+4] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* Multiply by broadcast A[i,k] */
    vaddpd  %ymm2, %ymm3, %ymm3     /* Accumulate */
    vmovupd %ymm3, (%rdx)           /* Store E[i, j:j+4] */
    addq    $32, %r10               /* B_row_ptr += 4*8 */
    addq    $32, %rdx               /* E_row_ptr += 4*8 */
    decq    %rax
    jnz     .Lmm1_inner_vec

    /* Scalar remainder for inner loop */
.Lmm1_inner_scl:
    movq    %rsi, %rax
    andq    $3, %rax                /* rem */
    testq   %rax, %rax
    jz      .Lmm1_next_k
.Lmm1_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %rax
    jnz     .Lmm1_inner_scl_loop

    /* Advance to next k */
.Lmm1_next_k:
    addq    $8, %r9                 /* A_elem_ptr += 8 */
    addq    %rbp, %r10              /* B_row_ptr += ldb (next row of B) */
    decq    %rax                    /* k_counter-- */
    jnz     .Lmm1_middle

    /* Advance to next i */
    addq    %rbp, %rcx              /* E_row_start += lde */
    addq    %rbx, %r8               /* A_row_ptr += lda */
    decq    %rdi                    /* ni-- */
    jnz     .Lmm1_outer


    /* ================================================================
     * Matmul 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
     * Registers (reused analogously):
     *   RDI = nj (rows)
     *   RSI = nl (cols)
     *   RDX = nm (middle)
     *   RCX = F_row_start
     *   R8  = C_row_ptr
     *   R9  = C_elem_ptr
     *   R10 = D_row_ptr
     *   R11 = D_base
     *   RBX = ldc = nm*8
     *   RBP = ldd = ldf = nl*8
     * ================================================================ */
    movq    8(%rsp),  %rdi          /* nj */
    movq    24(%rsp), %rsi          /* nl */
    movq    32(%rsp), %rdx          /* nm */
    movq    64(%rsp), %rcx          /* F */
    movq    72(%rsp), %r8           /* C */
    movq    80(%rsp), %r11          /* D_base */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = ldc = nm*8 */
    movq    %rsi, %rbp
    shlq    $3, %rbp                /* RBP = ldd = ldf = nl*8 */

.Lmm2_outer:
    /* Zero current row of F */
    movq    %rcx, %r10
    movq    %rsi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lmm2_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
.Lmm2_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %rax
    jnz     .Lmm2_zero_vec
.Lmm2_zero_scl:
    movq    %rsi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lmm2_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm2_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lmm2_zero_scl_loop

.Lmm2_middle_init:
    movq    32(%rsp), %rax          /* nm -> k_counter */
    movq    %r8, %r9                /* C_elem_ptr */
    movq    %r11, %r10              /* D_row_ptr */

.Lmm2_middle:
    vbroadcastsd (%r9), %ymm1

    movq    %rcx, %rdx              /* F_row_ptr */
    movq    %rsi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lmm2_inner_scl
.Lmm2_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %r10
    addq    $32, %rdx
    decq    %rax
    jnz     .Lmm2_inner_vec

.Lmm2_inner_scl:
    movq    %rsi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lmm2_next_k
.Lmm2_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %rax
    jnz     .Lmm2_inner_scl_loop

.Lmm2_next_k:
    addq    $8, %r9
    addq    %rbp, %r10              /* D_row_ptr += ldd */
    decq    %rax
    jnz     .Lmm2_middle

    addq    %rbp, %rcx              /* F_row_start += ldf */
    addq    %rbx, %r8               /* C_row_ptr += ldc */
    decq    %rdi                    /* nj-- */
    jnz     .Lmm2_outer


    /* ================================================================
     * Matmul 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
     * Registers:
     *   RDI = ni (rows)
     *   RSI = nl (cols)
     *   RDX = nj (middle)
     *   RCX = G_row_start
     *   R8  = E_row_ptr
     *   R9  = E_elem_ptr
     *   R10 = F_row_ptr
     *   R11 = F_base
     *   RBX = lde = nj*8
     *   RBP = ldf = ldg = nl*8
     * ================================================================ */
    movq    0(%rsp),  %rdi          /* ni */
    movq    24(%rsp), %rsi          /* nl */
    movq    8(%rsp),  %rdx          /* nj */
    movq    88(%rsp), %rcx          /* G */
    movq    40(%rsp), %r8           /* E */
    movq    64(%rsp), %r11          /* F_base */
    movq    %rdx, %rbx
    shlq    $3, %rbx                /* RBX = lde = nj*8 */
    movq    %rsi, %rbp
    shlq    $3, %rbp                /* RBP = ldf = ldg = nl*8 */

.Lmm3_outer:
    /* Zero current row of G */
    movq    %rcx, %r10
    movq    %rsi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lmm3_zero_scl
    vxorpd  %ymm0, %ymm0, %ymm0
.Lmm3_zero_vec:
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %rax
    jnz     .Lmm3_zero_vec
.Lmm3_zero_scl:
    movq    %rsi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lmm3_middle_init
    vxorpd  %xmm0, %xmm0, %xmm0
.Lmm3_zero_scl_loop:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lmm3_zero_scl_loop

.Lmm3_middle_init:
    movq    8(%rsp), %rax           /* nj -> k_counter */
    movq    %r8, %r9                /* E_elem_ptr */
    movq    %r11, %r10              /* F_row_ptr */

.Lmm3_middle:
    vbroadcastsd (%r9), %ymm1

    movq    %rcx, %rdx              /* G_row_ptr */
    movq    %rsi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lmm3_inner_scl
.Lmm3_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %r10
    addq    $32, %rdx
    decq    %rax
    jnz     .Lmm3_inner_vec

.Lmm3_inner_scl:
    movq    %rsi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lmm3_next_k
.Lmm3_inner_scl_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %rax
    jnz     .Lmm3_inner_scl_loop

.Lmm3_next_k:
    addq    $8, %r9
    addq    %rbp, %r10              /* F_row_ptr += ldf */
    decq    %rax
    jnz     .Lmm3_middle

    addq    %rbp, %rcx              /* G_row_start += ldg */
    addq    %rbx, %r8               /* E_row_ptr += lde */
    decq    %rdi                    /* ni-- */
    jnz     .Lmm3_outer


    /* --- Epilogue --- */
    addq    $96, %rsp
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
