    .text
    .globl mm3
    .type mm3, @function

/* mm3:
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = nm
   r9  = E
   8(%rsp)  = A
   16(%rsp) = B
   24(%rsp) = F
   32(%rsp) = C
   40(%rsp) = D
   48(%rsp) = G
*/
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    /* Save all arguments to stack */
    movq    %rdi, -88(%rbp)     /* ni */
    movq    %rsi, -80(%rbp)     /* nj */
    movq    %rdx, -72(%rbp)     /* nk */
    movq    %rcx, -64(%rbp)     /* nl */
    movq    %r8,  -56(%rbp)     /* nm */
    movq    %r9,  -48(%rbp)     /* E */

    /* Load stack args into local storage */
    movq    16(%rbp), %rax      /* A */
    movq    %rax, -40(%rbp)
    movq    24(%rbp), %rax      /* B */
    movq    %rax, -32(%rbp)
    movq    32(%rbp), %rax      /* F */
    movq    %rax, -24(%rbp)
    movq    40(%rbp), %rax      /* C */
    movq    %rax, -16(%rbp)
    movq    48(%rbp), %rax      /* D */
    movq    %rax, -8(%rbp)
    movq    56(%rbp), %rax      /* G */
    movq    %rax, 0(%rbp)       /* store at top of frame, but that's at rbp, so use different spot */
    /* Actually let me use proper offsets */
    
    /* Let me just use rbx, r12, r13, r14, r15 for the pointers */
    /* I have 6 pointers: A, B, F, C, D, G. Plus I need scratch regs. */
    /* Let me store A, B, C, D, G in stack and keep E, F in registers */
    
    movq    16(%rbp), %rax      /* A */
    movq    %rax, -88(%rbp)     /* reuse ni slot since we saved it */
    movq    24(%rbp), %rax      /* B */
    movq    %rax, -80(%rbp)     /* reuse nj slot */
    movq    40(%rbp), %rax      /* C */
    movq    %rax, -72(%rbp)     /* reuse nk slot */
    movq    48(%rbp), %rax      /* D */
    movq    %rax, -64(%rbp)     /* reuse nl slot */
    movq    56(%rbp), %rax      /* G */
    movq    %rax, -56(%rbp)     /* reuse nm slot */

    /* Keep E in r9 (caller-saved, but we need to save it) */
    /* Actually, let me store E too and use registers carefully */
    movq    %r9, -48(%rbp)      /* E */

    /* I'll use rbx for loop counter i, r12 for j, r13 for k */
    /* And push pointers to registers when needed */

    /* ---------- First pass: E = A * B ---------- */
    movq    -88(%rbp), %rax     /* ni (actually now points to matrix A, but we saved ni elsewhere) */
    /* Wait, I overwrote -88(%rbp). I need to save ni, nj, nk, nl, nm properly first. */
    
    /* Let me restart with proper frame layout */
    
    /* Better approach: save all input parameters first, then use registers */
    
    movq    %rdi, -104(%rbp)    /* ni */
    movq    %rsi, -96(%rbp)     /* nj */
    movq    %rdx, -88(%rbp)     /* nk */
    movq    %rcx, -80(%rbp)     /* nl */
    movq    %r8,  -72(%rbp)     /* nm */
    movq    %r9,  -64(%rbp)     /* E */
    
    /* Stack arguments: at rbp+16, rbp+24, rbp+32, rbp+40, rbp+48, rbp+56 */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     /* A */
    movq    24(%rbp), %rax
    movq    %rax, -48(%rbp)     /* B */
    movq    32(%rbp), %rax
    movq    %rax, -40(%rbp)     /* F */
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)     /* C */
    movq    48(%rbp), %rax
    movq    %rax, -24(%rbp)     /* D */
    movq    56(%rbp), %rax
    movq    %rax, -16(%rbp)     /* G */

    /* Now I have all parameters saved. Use rbx, r12, r13, r14, r15 for scratch */
    /* But I must preserve these at the end. I'll push/pop them. */

    /* ---------- First pass: E = A * B (ni*nk x nk*nj -> ni*nj) ---------- */
    movq    -104(%rbp), %rax    /* ni */
    imulq   -96(%rbp), %rax     /* ni * nj */
    testq   %rax, %rax
    jle     .L_done_first

    /* Zero E */
    movq    -64(%rbp), %rcx     /* E */
    xorl    %edx, %edx
.L_zero_E:
    vmovsd  %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_E

    /* Loop over i, j */
    xorl    %ebx, %ebx         /* i = 0 (rbx) */
.L_outer_i:
    cmpq    -104(%rbp), %rbx   /* i < ni */
    jge     .L_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_mid_j:
    cmpq    -96(%rbp), %r12    /* j < nj */
    jge     .L_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator */
.L_k_loop_E:
    cmpq    -88(%rbp), %r13    /* k < nk */
    jge     .L_reduce_E

    /* Compute A[i][k] offset: i*nk + k */
    movq    -88(%rbp), %rax    /* nk */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -56(%rbp), %r14    /* A + offset */
    vmovsd  (%r14), %xmm2

    /* Compute B[k][j] offset: k*nj + j */
    movq    -96(%rbp), %rax    /* nj */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -48(%rbp), %r15    /* B + offset */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_k_loop_E

.L_reduce_E:
    /* Store result to E[i][j] = i*nj + j */
    movq    -96(%rbp), %rax    /* nj */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -64(%rbp), %rdx    /* E */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_mid_j
.L_next_i:
    incq    %rbx
    jmp     .L_outer_i
.L_end_outer_i:
.L_done_first:

    /* ---------- Second pass: F = C * D (nj*nm x nm*nl -> nj*nl) ---------- */
    movq    -96(%rbp), %rax    /* nj */
    imulq   -80(%rbp), %rax    /* nj * nl */
    testq   %rax, %rax
    jle     .L_done_second

    /* Zero F */
    movq    -40(%rbp), %rcx    /* F */
    xorl    %edx, %edx
.L_zero_F:
    vmovsd  %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_F

    xorl    %ebx, %ebx         /* i = 0 */
.L_F_outer_i:
    cmpq    -96(%rbp), %rbx   /* i < nj */
    jge     .L_F_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_F_mid_j:
    cmpq    -80(%rbp), %r12    /* j < nl */
    jge     .L_F_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_F_k_loop:
    cmpq    -72(%rbp), %r13    /* k < nm */
    jge     .L_F_reduce

    /* C[i][k] offset: i*nm + k */
    movq    -72(%rbp), %rax    /* nm */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -32(%rbp), %r14    /* C */
    vmovsd  (%r14), %xmm2

    /* D[k][j] offset: k*nl + j */
    movq    -80(%rbp), %rax    /* nl */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -24(%rbp), %r15    /* D */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_F_k_loop

.L_F_reduce:
    /* Store to F[i][j] = i*nl + j */
    movq    -80(%rbp), %rax    /* nl */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -40(%rbp), %rdx    /* F */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_F_mid_j
.L_F_next_i:
    incq    %rbx
    jmp     .L_F_outer_i
.L_F_end_outer_i:
.L_done_second:

    /* ---------- Third pass: G = E * F (ni*nj x nj*nl -> ni*nl) ---------- */
    movq    -104(%rbp), %rax   /* ni */
    imulq   -80(%rbp), %rax    /* ni * nl */
    testq   %rax, %rax
    jle     .L_done_third

    xorl    %ebx, %ebx         /* i = 0 */
.L_G_outer_i:
    cmpq    -104(%rbp), %rbx   /* i < ni */
    jge     .L_G_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_G_mid_j:
    cmpq    -80(%rbp), %r12    /* j < nl */
    jge     .L_G_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_G_k_loop:
    cmpq    -96(%rbp), %r13    /* k < nj */
    jge     .L_G_reduce

    /* E[i][k] offset: i*nj + k */
    movq    -96(%rbp), %rax    /* nj */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -64(%rbp), %r14    /* E */
    vmovsd  (%r14), %xmm2

    /* F[k][j] offset: k*nl + j */
    movq    -80(%rbp), %rax    /* nl */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -40(%rbp), %r15    /* F */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_G_k_loop

.L_G_reduce:
    /* Store to G[i][j] = i*nl + j */
    movq    -80(%rbp), %rax    /* nl */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -16(%rbp), %rdx    /* G */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_G_mid_j
.L_G_next_i:
    incq    %rbx
    jmp     .L_G_outer_i
.L_G_end_outer_i:
.L_done_third:

    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
