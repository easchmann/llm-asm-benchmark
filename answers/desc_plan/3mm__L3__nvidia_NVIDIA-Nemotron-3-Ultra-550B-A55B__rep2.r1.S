.section .text
.globl mm3
.type mm3, @function
mm3:
    /* ---------- Prologue ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Save register arguments to callee-saved registers ---------- */
    movq    %rdi, %rbx        /* ni  */
    movq    %rsi, %rbp        /* nj  */
    movq    %rdx, %r12        /* nk  */
    movq    %rcx, %r13        /* nl  */
    movq    %r8,  %r14        /* nm  */
    movq    %r9,  %r15        /* E   */

    /* ---------- Load stack arguments (offsets account for 6 pushes = 48 bytes) ---------- */
    movq    56(%rsp), %rsi    /* A */
    movq    64(%rsp), %rdx    /* B */
    movq    72(%rsp), %rcx    /* F */
    movq    80(%rsp), %r8     /* C */
    movq    88(%rsp), %r9     /* D */
    movq    96(%rsp), %r10    /* G */

    /* ================================================================
     * Phase 1:  E = A * B    (ni x nk) * (nk x nj) -> (ni x nj)
     * Dimensions: ni(RBX), nj(RBP), nk(R12)
     * Pointers:   A(RSI), B(RDX), E(R15)
     * ================================================================ */
    movq    %rbx, %rdi                /* i_counter = ni */
    movq    %rsi, %r8                 /* A_row_ptr = A */
    movq    %r15, %r9                 /* E_row_ptr = E */
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r10                /* stride_A = nk*8 */
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r11                /* stride_B = stride_E = nj*8 */
    movq    %rdx, %rcx                /* B_base = B */

.Lp1_i_loop:
    /* ---- Zero E row (R9) for nj elements ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbp, %rax                /* nj */
    shrq    $2, %rax                  /* vec_cnt = nj/4 */
    xorq    %rsi, %rsi                /* byte offset */
    testq   %rax, %rax
    jz      .Lp1_zero_rem
.Lp1_zero_vec:
    vmovupd %ymm0, (%r9, %rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lp1_zero_vec
.Lp1_zero_rem:
    movq    %rbp, %r14                /* nj */
    andq    $3, %r14                  /* rem = nj % 4 */
    testq   %r14, %r14
    jz      .Lp1_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp1_zero_scalar:
    vmovsd  %xmm0, (%r9, %rsi)
    addq    $8, %rsi
    decq    %r14
    jnz     .Lp1_zero_scalar
.Lp1_zero_done:

    /* ---- k-loop setup ---- */
    movq    %r8, %rsi                 /* A_elem_ptr = A_row_ptr */
    movq    %rdx, %rcx                /* B_row_ptr = B_base */
    movq    %r12, %rax                /* k_counter = nk */

.Lp1_k_loop:
    vbroadcastsd (%rsi), %ymm0        /* broadcast A[i,k] */
    movq    %rbp, %r14
    shrq    $2, %r14                  /* vec_cnt = nj/4 */
    xorq    %r13, %r13                /* byte offset (R13 = nl, clobbered here) */
    testq   %r14, %r14
    jz      .Lp1_rem_loop
.Lp1_vec_loop:
    vmovupd (%rcx, %r13), %ymm1       /* B[k, j:j+4] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r9, %r13), %ymm2        /* E[i, j:j+4] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %r13)
    addq    $32, %r13
    decq    %r14
    jnz     .Lp1_vec_loop
.Lp1_rem_loop:
    movq    %rbp, %r14
    andq    $3, %r14                  /* rem = nj % 4 */
    testq   %r14, %r14
    jz      .Lp1_k_next
.Lp1_scalar_loop:
    vmovsd  (%rcx, %r13), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r9, %r13), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9, %r13)
    addq    $8, %r13
    decq    %r14
    jnz     .Lp1_scalar_loop
.Lp1_k_next:
    addq    $8, %rsi                  /* A_elem_ptr++ */
    addq    %r11, %rcx                /* B_row_ptr += stride_B */
    decq    %rax
    jnz     .Lp1_k_loop

    addq    %r10, %r8                 /* A_row_ptr += stride_A */
    addq    %r11, %r9                 /* E_row_ptr += stride_E */
    decq    %rdi
    jnz     .Lp1_i_loop

    /* Restore R13 (nl), R14 (nm) for Phase 2 */
    movq    16(%rsp), %r13
    movq    8(%rsp), %r14

    /* ================================================================
     * Phase 2:  F = C * D    (nj x nm) * (nm x nl) -> (nj x nl)
     * Dimensions: nj(RBP), nm(R14), nl(R13)
     * Pointers:   C(80(%rsp)), D(88(%rsp)), F(72(%rsp))
     * ================================================================ */
    movq    %rbp, %rdi                /* i_counter = nj */
    movq    80(%rsp), %rsi            /* C_row_ptr = C */
    movq    72(%rsp), %r10            /* F_row_ptr = F */
    movq    %r14, %r11
    shlq    $3, %r11                  /* stride_C = nm*8 */
    movq    %r13, %rax
    shlq    $3, %rax                  /* RAX = stride_D = stride_F = nl*8 */
    movq    %r14, %r8                 /* k_counter = nm */
    movq    88(%rsp), %rcx            /* D_base = D */

.Lp2_i_loop:
    /* ---- Zero F row (R10) for nl elements ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r12                /* nl */
    shrq    $2, %r12                  /* vec_cnt = nl/4 */
    xorq    %rbx, %rbx                /* offset (RBX = ni, free here) */
    testq   %r12, %r12
    jz      .Lp2_zero_rem
.Lp2_zero_vec:
    vmovupd %ymm0, (%r10, %rbx)
    addq    $32, %rbx
    decq    %r12
    jnz     .Lp2_zero_vec
.Lp2_zero_rem:
    movq    %r13, %r12
    andq    $3, %r12                  /* rem = nl % 4 */
    testq   %r12, %r12
    jz      .Lp2_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp2_zero_scalar:
    vmovsd  %xmm0, (%r10, %rbx)
    addq    $8, %rbx
    decq    %r12
    jnz     .Lp2_zero_scalar
.Lp2_zero_done:

    /* ---- k-loop setup ---- */
    movq    %rsi, %r9                 /* C_elem_ptr = C_row_ptr */
    movq    %rcx, %rdx                /* D_row_ptr = D_base */
    /* k_counter in %r8 (nm) */

.Lp2_k_loop:
    vbroadcastsd (%r9), %ymm0         /* broadcast C[i,k] */
    movq    %r13, %r12
    shrq    $2, %r12                  /* vec_cnt = nl/4 */
    xorq    %rbx, %rbx                /* offset */
    testq   %r12, %r12
    jz      .Lp2_rem_loop
.Lp2_vec_loop:
    vmovupd (%rdx, %rbx), %ymm1       /* D[k, l:l+4] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10, %rbx), %ymm2       /* F[i, l:l+4] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rbx)
    addq    $32, %rbx
    decq    %r12
    jnz     .Lp2_vec_loop
.Lp2_rem_loop:
    movq    %r13, %r12
    andq    $3, %r12                  /* rem = nl % 4 */
    testq   %r12, %r12
    jz      .Lp2_k_next
.Lp2_scalar_loop:
    vmovsd  (%rdx, %rbx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r10, %rbx), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %rbx)
    addq    $8, %rbx
    decq    %r12
    jnz     .Lp2_scalar_loop
.Lp2_k_next:
    addq    $8, %r9                   /* C_elem_ptr++ */
    addq    %rax, %rdx                /* D_row_ptr += stride_D */
    decq    %r8
    jnz     .Lp2_k_loop

    addq    %r11, %rsi                /* C_row_ptr += stride_C */
    addq    %rax, %r10                /* F_row_ptr += stride_F */
    decq    %rdi
    jnz     .Lp2_i_loop

    /* ================================================================
     * Phase 3:  G = E * F    (ni x nj) * (nj x nl) -> (ni x nl)
     * Dimensions: ni(RBX), nj(RBP), nl(R13)
     * Pointers:   E(R15), F(72(%rsp)), G(96(%rsp))
     * ================================================================ */
    movq    %rbx, %rdi                /* i_counter = ni */
    movq    %r15, %rsi                /* E_row_ptr = E */
    movq    96(%rsp), %r8             /* G_row_ptr = G */
    movq    72(%rsp), %rdx            /* F_base = F */
    movq    %rbp, %r9
    shlq    $3, %r9                   /* stride_E = nj*8 */
    movq    %r13, %r11
    shlq    $3, %r11                  /* stride_F = stride_G = nl*8 */
    movq    %rbp, %rax                /* k_counter = nj */

.Lp3_i_loop:
    /* ---- Zero G row (R8) for nl elements ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r12                /* nl */
    shrq    $2, %r12                  /* vec_cnt = nl/4 */
    xorq    %rbx, %rbx                /* offset (RBX free) */
    testq   %r12, %r12
    jz      .Lp3_zero_rem
.Lp3_zero_vec:
    vmovupd %ymm0, (%r8, %rbx)
    addq    $32, %rbx
    decq    %r12
    jnz     .Lp3_zero_vec
.Lp3_zero_rem:
    movq    %r13, %r12
    andq    $3, %r12                  /* rem = nl % 4 */
    testq   %r12, %r12
    jz      .Lp3_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
.Lp3_zero_scalar:
    vmovsd  %xmm0, (%r8, %rbx)
    addq    $8, %rbx
    decq    %r12
    jnz     .Lp3_zero_scalar
.Lp3_zero_done:

    /* ---- k-loop setup ---- */
    movq    %rdx, %rcx                /* F_row_ptr = F_base */
    movq    %rsi, %r10                /* E_elem_ptr = E_row_ptr */
    /* k_counter in %rax (nj) */

.Lp3_k_loop:
    vbroadcastsd (%r10), %ymm0        /* broadcast E[i,k] */
    movq    %r13, %r12
    shrq    $2, %r12                  /* vec_cnt = nl/4 */
    xorq    %rbx, %rbx                /* offset */
    testq   %r12, %r12
    jz      .Lp3_rem_loop
.Lp3_vec_loop:
    vmovupd (%rcx, %rbx), %ymm1       /* F[k, l:l+4] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8, %rbx), %ymm2        /* G[i, l:l+4] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %rbx)
    addq    $32, %rbx
    decq    %r12
    jnz     .Lp3_vec_loop
.Lp3_rem_loop:
    movq    %r13, %r12
    andq    $3, %r12                  /* rem = nl % 4 */
    testq   %r12, %r12
    jz      .Lp3_k_next
.Lp3_scalar_loop:
    vmovsd  (%rcx, %rbx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8, %rbx), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rbx)
    addq    $8, %rbx
    decq    %r12
    jnz     .Lp3_scalar_loop
.Lp3_k_next:
    addq    $8, %r10                  /* E_elem_ptr++ */
    addq    %r11, %rcx                /* F_row_ptr += stride_F */
    decq    %rax
    jnz     .Lp3_k_loop

    addq    %r9, %rsi                 /* E_row_ptr += stride_E */
    addq    %r11, %r8                 /* G_row_ptr += stride_G */
    decq    %rdi
    jnz     .Lp3_i_loop

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
