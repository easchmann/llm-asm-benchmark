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

    /* Save nl (rcx) in the red zone (safe because no function calls) */
    movq    %rcx, -8(%rsp)

    /* Load B, C, D from stack (after 6 pushes, they are at 56, 64, 72(%rsp)) */
    movq    56(%rsp), %r10       /* B */
    movq    64(%rsp), %r11       /* C */
    movq    72(%rsp), %r12       /* D */

    /* Register setup:
       rdi = ni, rsi = nj, rdx = nk,
       r8  = tmp, r9 = A (from calling convention)
       xmm0 = alpha, xmm1 = beta
    */
    movq    %r8, %r13            /* r13 = tmp base */
    movq    %r9, %r14            /* r14 = A base */

    movq    %rsi, %r9
    andq    $-4, %r9             /* r9 = nj & -4 (vector limit for Phase 1) */

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    xorq    %rbx, %rbx           /* i = 0 */
.L_i_loop1:
    /* tmp_row = tmp_base + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %r8   /* r8 = tmp_row */

    /* Zero tmp_row (nj elements) */
    /* Vector part */
    movq    %r9, %rax            /* nj & -4 */
    testq   %rax, %rax
    jz      .L_zero_scalar1
    vxorpd  %ymm2, %ymm2, %ymm2  /* ymm2 = 0 */
    xorq    %rax, %rax           /* j = 0 */
.L_zero_vec1:
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .L_zero_vec1
.L_zero_scalar1:
    /* Scalar tail */
    movq    %rsi, %rax           /* nj */
    subq    %r9, %rax            /* remaining = nj - (nj & -4) */
    jz      .L_zero_done1
    leaq    (%r8,%r9,8), %rcx    /* rcx = start of scalar part */
.L_zero_scalar_loop1:
    vmovsd  %xmm2, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .L_zero_scalar_loop1
.L_zero_done1:

    /* k-loop */
    xorq    %rbp, %rbp           /* k = 0 */
.L_k_loop1:
    /* s = alpha * A[i][k] */
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %rbp, %rax
    leaq    (%r14,%rax,8), %rax  /* rax = &A[i][k] */
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2  /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2    /* broadcast to ymm2 */

    /* B_row = B_base + k * nj * 8 */
    movq    %rbp, %rcx
    imulq   %rsi, %rcx
    leaq    (%r10,%rcx,8), %rcx  /* rcx = B_row */

    /* j loop over nj */
    testq   %r9, %r9
    jz      .L_scalar_j1
    xorq    %r15, %r15           /* j = 0 */
.L_vec_j1:
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%r15,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r15,8)
    addq    $4, %r15
    cmpq    %r9, %r15
    jl      .L_vec_j1
.L_scalar_j1:
    movq    %rsi, %rax           /* nj */
    subq    %r9, %rax            /* remaining */
    jz      .L_k_done1
    leaq    (%r8,%r9,8), %r15    /* r15 = tmp_row scalar start */
    leaq    (%rcx,%r9,8), %rcx   /* rcx = B_row scalar start */
.L_scalar_j_loop1:
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r15), %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)
    addq    $8, %rcx
    addq    $8, %r15
    decq    %rax
    jnz     .L_scalar_j_loop1
.L_k_done1:
    incq    %rbp
    cmpq    %rdx, %rbp           /* nk */
    jl      .L_k_loop1

    incq    %rbx
    cmpq    %rdi, %rbx           /* ni */
    jl      .L_i_loop1

    /* ---------- Phase 2: D = beta * D + tmp * C ---------- */
    /* Retrieve nl from red zone */
    movq    -8(%rsp), %r8        /* nl */
    movq    %r8, %rdx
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
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %r15, %r15           /* l = 0 */
.L_scale_vec2:
    vmovupd (%rcx,%r15,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r15,8)
    addq    $4, %r15
    cmpq    %rax, %r15
    jl      .L_scale_vec2
.L_scale_scalar2:
    leaq    (%rcx,%r9,8), %rdx   /* rdx = D_row scalar start */
    movq    %r8, %rax            /* nl */
    subq    %r9, %rax            /* remaining */
    jz      .L_scale_done2
.L_scale_scalar_loop2:
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    decq    %rax
    jnz     .L_scale_scalar_loop2
.L_scale_done2:

    /* tmp_row = tmp_base + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %r10  /* r10 = tmp_row */

    xorq    %rbp, %rbp           /* j = 0 */
.L_j_loop2:
    /* broadcast tmp[i][j] */
    vmovsd  (%r10,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row = C_base + j * nl * 8 */
    movq    %rbp, %rax
    imulq   %r8, %rax
    leaq    (%r11,%rax,8), %rax  /* rax = C_row */

    /* l loop over nl */
    testq   %r9, %r9
    jz      .L_scalar_l2
    xorq    %r15, %r15           /* l = 0 */
.L_vec_l2:
    vmovupd (%rax,%r15,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rcx,%r15,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%r15,8)
    addq    $4, %r15
    cmpq    %r9, %r15
    jl      .L_vec_l2
.L_scalar_l2:
    leaq    (%rcx,%r9,8), %r15   /* r15 = D_row scalar start */
    leaq    (%rax,%r9,8), %rax   /* rax = C_row scalar start */
    movq    %r8, %rdx            /* nl */
    subq    %r9, %rdx            /* remaining */
    jz      .L_j_done2
.L_scalar_l_loop2:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r15), %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)
    addq    $8, %rax
    addq    $8, %r15
    decq    %rdx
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
