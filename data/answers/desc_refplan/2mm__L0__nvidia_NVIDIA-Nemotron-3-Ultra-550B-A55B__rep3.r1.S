.globl mm2
.type mm2,@function
mm2:
    /* Prologue: save callee-saved registers and A (in r9) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9                  /* save A base pointer */
    subq    $8, %rsp             /* allocate slot for nl */
    movq    %rcx, (%rsp)         /* save nl */

    /* Load B, C, D from stack (after 7 pushes + 8 bytes, they are at 72, 80, 88(%rsp)) */
    movq    72(%rsp), %r10       /* B */
    movq    80(%rsp), %r11       /* C */
    movq    88(%rsp), %r12       /* D */

    /* Registers now:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl (but nl saved on stack),
       r8  = tmp, r9  free, r10 = B, r11 = C, r12 = D
       xmm0 = alpha, xmm1 = beta
    */

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    movq    %rsi, %r9
    andq    $-4, %r9             /* r9 = nj & -4 (vector loop limit) */

    xorq    %rbx, %rbx           /* i = 0 */
.L_i_loop1:
    /* tmp_row = tmp + i*nj*8 */
    movq    %r8, %r13
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %r13

    /* Zero tmp_row (nj elements) */
    /* Vector part */
    movq    %r9, %rax            /* nj & -4 */
    testq   %rax, %rax
    jz      .L_zero_scalar1
    vxorpd  %ymm2, %ymm2, %ymm2  /* ymm2 = 0 */
    xorq    %rcx, %rcx           /* j = 0 */
.L_zero_vec1:
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_zero_vec1
.L_zero_scalar1:
    /* Scalar tail */
    movq    %rsi, %rcx           /* nj */
    subq    %r9, %rcx            /* remaining = nj - (nj & -4) */
    jz      .L_zero_done1
    leaq    (%r13,%r9,8), %rax   /* rax = start of scalar part in tmp_row */
    xorq    %rdx, %rdx           /* not used, just to have a zero register? Actually we can use rcx as counter */
    /* Use rcx as counter, rax as pointer */
.L_zero_scalar_loop1:
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_zero_scalar_loop1
.L_zero_done1:

    /* A_row = A + i*nk*8 (A base is at 8(%rsp)) */
    movq    8(%rsp), %r14        /* load A base */
    movq    %rbx, %rax
    imulq   %rdx, %rax           /* i*nk */
    leaq    (%r14,%rax,8), %r14

    xorq    %rbp, %rbp           /* k = 0 */
.L_k_loop1:
    /* s = alpha * A[i][k] */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2  /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2    /* broadcast to ymm2 */

    /* B_row = B + k*nj*8 */
    movq    %r10, %r15
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%r15,%rax,8), %r15

    /* j loop over nj */
    movq    %r9, %rax            /* nj & -4 */
    testq   %rax, %rax
    jz      .L_scalar_j1
    xorq    %rcx, %rcx           /* j = 0 */
.L_vec_j1:
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_vec_j1
.L_scalar_j1:
    movq    %rsi, %rcx           /* nj */
    subq    %r9, %rcx            /* remaining */
    jz      .L_k_done1
    leaq    (%r13,%r9,8), %rax   /* rax = tmp_row scalar start */
    leaq    (%r15,%r9,8), %r15   /* r15 = B_row scalar start (ok to modify) */
.L_scalar_j_loop1:
    vmovsd  (%r15), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %r15
    addq    $8, %rax
    decq    %rcx
    jnz     .L_scalar_j_loop1
.L_k_done1:
    incq    %rbp
    cmpq    %rdx, %rbp           /* nk */
    jl      .L_k_loop1

    incq    %rbx
    cmpq    %rdi, %rbx           /* ni */
    jl      .L_i_loop1

    /* ---------- Phase 2: D = beta * D + tmp * C ---------- */
    movq    (%rsp), %rdx         /* reload nl */
    movq    %rdx, %r9
    andq    $-4, %r9             /* r9 = nl & -4 */
    vbroadcastsd %xmm1, %ymm3    /* ymm3 = broadcast(beta) */

    xorq    %rbx, %rbx           /* i = 0 */
.L_i_loop2:
    /* D_row = D + i*nl*8 */
    movq    %r12, %r14
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r14,%rax,8), %r14

    /* Scale D_row by beta */
    movq    %r9, %rax            /* nl & -4 */
    testq   %rax, %rax
    jz      .L_scale_scalar2
    xorq    %rcx, %rcx           /* l = 0 */
.L_scale_vec2:
    vmovupd (%r14,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_scale_vec2
.L_scale_scalar2:
    movq    %rdx, %rcx           /* nl */
    subq    %r9, %rcx            /* remaining */
    jz      .L_scale_done2
    leaq    (%r14,%r9,8), %rax   /* rax = D_row scalar start */
.L_scale_scalar_loop2:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_scale_scalar_loop2
.L_scale_done2:

    /* tmp_row = tmp + i*nj*8 */
    movq    %r8, %r13
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r13,%rax,8), %r13

    xorq    %rbp, %rbp           /* j = 0 */
.L_j_loop2:
    /* broadcast tmp[i][j] */
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row = C + j*nl*8 */
    movq    %r11, %r15
    movq    %rbp, %rax
    imulq   %rdx, %rax
    leaq    (%r15,%rax,8), %r15

    /* l loop over nl */
    movq    %r9, %rax            /* nl & -4 */
    testq   %rax, %rax
    jz      .L_scalar_l2
    xorq    %rcx, %rcx           /* l = 0 */
.L_vec_l2:
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rcx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .L_vec_l2
.L_scalar_l2:
    movq    %rdx, %rcx           /* nl */
    subq    %r9, %rcx            /* remaining */
    jz      .L_j_done2
    leaq    (%r14,%r9,8), %rax   /* rax = D_row scalar start */
    leaq    (%r15,%r9,8), %r15   /* r15 = C_row scalar start (ok to modify) */
.L_scalar_l_loop2:
    vmovsd  (%r15), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %r15
    addq    $8, %rax
    decq    %rcx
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
    addq    $8, %rsp             /* deallocate nl slot */
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
