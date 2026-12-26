.globl mm2
.type mm2,@function
mm2:
    /* Prologue: save callee-saved registers (6 pushes = 48 bytes) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load B, C, D from stack (after 6 pushes, they are at 56, 64, 72(%rsp)) */
    movq    56(%rsp), %r10       /* B */
    movq    64(%rsp), %r11       /* C */
    movq    72(%rsp), %r12       /* D */

    /* Register setup:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl,
       r8  = tmp, r9 = A (from calling convention)
       xmm0 = alpha, xmm1 = beta
    */
    movq    %r9, %r14            /* r14 = A base */
    movq    %r8, %r13            /* r13 = tmp base */
    movq    %rcx, %r8            /* r8 = nl (saved for Phase 2) */

    movq    %rsi, %r9
    andq    $-4, %r9             /* r9 = nj & -4 (vector limit for Phase 1) */

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    xorq    %rbx, %rbx           /* i = 0 */
.L_i_loop1:
    /* tmp_row = tmp_base + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %rcx  /* rcx = tmp_row */

    /* Zero tmp_row (nj elements) */
    /* Vector part */
    movq    %r9, %rax            /* nj & -4 */
    testq   %rax, %rax
    jz      .L_zero_scalar1
    vxorpd  %ymm2, %ymm2, %ymm2  /* ymm2 = 0 */
    xorq    %rbp, %rbp           /* j = 0 */
.L_zero_vec1:
    vmovupd %ymm2, (%rcx,%rbp,8)
    addq    $4, %rbp
    cmpq    %rax, %rbp
    jl      .L_zero_vec1
.L_zero_scalar1:
    /* Scalar tail */
    movq    %rsi, %rbp           /* nj */
    subq    %r9, %rbp            /* remaining = nj - (nj & -4) */
    jz      .L_zero_done1
    leaq    (%rcx,%r9,8), %rax   /* rax = start of scalar part */
.L_zero_scalar_loop1:
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .L_zero_scalar_loop1
.L_zero_done1:

    /* A_row = A_base + i * nk * 8 */
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r14,%rax,8), %r15  /* r15 = A_row (keep for k-loop) */

    xorq    %rbp, %rbp           /* k = 0 */
.L_k_loop1:
    /* s = alpha * A[i][k] */
    vmovsd  (%r15,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2  /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2    /* broadcast to ymm2 */

    /* B_row = B_base + k * nj * 8 */
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %rax  /* rax = B_row */

    /* j loop over nj */
    movq    %r9, %rbp            /* nj & -4 */
    testq   %rbp, %rbp
    jz      .L_scalar_j1
    xorq    %r14, %r14           /* j = 0 (use r14 as temp index) */
.L_vec_j1:
    vmovupd (%rax,%r14,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rcx,%r14,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%r14,8)
    addq    $4, %r14
    cmpq    %rbp, %r14
    jl      .L_vec_j1
.L_scalar_j1:
    movq    %rsi, %rbp           /* nj */
    subq    %r9, %rbp            /* remaining */
    jz      .L_k_done1
    leaq    (%rcx,%r9,8), %r14   /* r14 = tmp_row scalar start */
    leaq    (%rax,%r9,8), %rax   /* rax = B_row scalar start */
.L_scalar_j_loop1:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14)
    addq    $8, %rax
    addq    $8, %r14
    decq    %rbp
    jnz     .L_scalar_j_loop1
.L_k_done1:
    incq    %rbp                 /* k++ (rbp was used for j, now reused for k) */
    cmpq    %rdx, %rbp           /* nk */
    jl      .L_k_loop1

    incq    %rbx
    cmpq    %rdi, %rbx           /* ni */
    jl      .L_i_loop1

    /* ---------- Phase 2: D = beta * D + tmp * C ---------- */
    movq    %r8, %rdx            /* reload nl */
    movq    %rdx, %r9
    andq    $-4, %r9             /* r9 = nl & -4 */
    vbroadcastsd %xmm1, %ymm3    /* ymm3 = broadcast(beta) */

    xorq    %rbx, %rbx           /* i = 0 */
.L_i_loop2:
    /* D_row = D_base + i * nl * 8 */
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r12,%rax,8), %rcx  /* rcx = D_row */

    /* Scale D_row by beta */
    movq    %r9, %rax            /* nl & -4 */
    testq   %rax, %rax
    jz      .L_scale_scalar2
    vxorpd  %ymm4, %ymm4, %ymm4  /* dummy */
    xorq    %rbp, %rbp           /* l = 0 */
.L_scale_vec2:
    vmovupd (%rcx,%rbp,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rbp,8)
    addq    $4, %rbp
    cmpq    %rax, %rbp
    jl      .L_scale_vec2
.L_scale_scalar2:
    movq    %rdx, %rbp           /* nl */
    subq    %r9, %rbp            /* remaining */
    jz      .L_scale_done2
    leaq    (%rcx,%r9,8), %rax   /* rax = D_row scalar start */
.L_scale_scalar_loop2:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .L_scale_scalar_loop2
.L_scale_done2:

    /* tmp_row = tmp_base + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %r15  /* r15 = tmp_row */

    xorq    %rbp, %rbp           /* j = 0 */
.L_j_loop2:
    /* broadcast tmp[i][j] */
    vmovsd  (%r15,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row = C_base + j * nl * 8 */
    movq    %rbp, %rax
    imulq   %rdx, %rax
    leaq    (%r11,%rax,8), %rax  /* rax = C_row */

    /* l loop over nl */
    movq    %r9, %r14            /* nl & -4 */
    testq   %r14, %r14
    jz      .L_scalar_l2
    xorq    %r13, %r13           /* l = 0 (use r13 as temp index) */
.L_vec_l2:
    vmovupd (%rax,%r13,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rcx,%r13,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%r13,8)
    addq    $4, %r13
    cmpq    %r14, %r13
    jl      .L_vec_l2
.L_scalar_l2:
    movq    %rdx, %r14           /* nl */
    subq    %r9, %r14            /* remaining */
    jz      .L_j_done2
    leaq    (%rcx,%r9,8), %r13   /* r13 = D_row scalar start */
    leaq    (%rax,%r9,8), %rax   /* rax = C_row scalar start */
.L_scalar_l_loop2:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13)
    addq    $8, %rax
    addq    $8, %r13
    decq    %r14
    jnz     .L_scalar_l_loop2
.L_j_done2:
    incq    %rbp
    cmpq    %rsi, %rbp           /* nj */
    jl      .L_j_loop2

    incq    %rbx
    cmpq    %rdi, %rbx           /* ni */
    jl      .L_i_loop2

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
