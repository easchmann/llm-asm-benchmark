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
    subq    $120, %rsp

    /* Save sizes and pointers (all local vars below -48(%rbp) to avoid clobbering saved regs) */
    movq    %rdi, -48(%rbp)     /* ni */
    movq    %rsi, -56(%rbp)     /* nj */
    movq    %rdx, -64(%rbp)     /* nk */
    movq    %rcx, -72(%rbp)     /* nl */
    movq    %r8,  -80(%rbp)     /* nm */
    movq    %r9,  -88(%rbp)     /* E */

    movq    16(%rbp), %rax
    movq    %rax, -96(%rbp)     /* A */
    movq    24(%rbp), %rax
    movq    %rax, -104(%rbp)    /* B */
    movq    32(%rbp), %rax
    movq    %rax, -112(%rbp)    /* F */
    movq    40(%rbp), %rax
    movq    %rax, -120(%rbp)    /* C */
    movq    48(%rbp), %rax
    movq    %rax, -128(%rbp)    /* D */
    movq    56(%rbp), %rax
    movq    %rax, -136(%rbp)    /* G */

    /* ---------- First pass: E = A * B (ni*nk x nk*nj -> ni*nj) ---------- */
    movq    -48(%rbp), %rax     /* ni */
    imulq   -56(%rbp), %rax     /* ni * nj */
    testq   %rax, %rax
    jle     .L_done_first

    /* Zero E */
    movq    -88(%rbp), %rcx     /* E */
    xorl    %edx, %edx
.L_zero_E:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_E

    /* Loop over i, j */
    xorl    %ebx, %ebx         /* i = 0 */
.L_outer_i:
    cmpq    -48(%rbp), %rbx    /* i < ni */
    jge     .L_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_mid_j:
    cmpq    -56(%rbp), %r12    /* j < nj */
    jge     .L_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_k_loop_E:
    cmpq    -64(%rbp), %r13    /* k < nk */
    jge     .L_reduce_E

    /* A[i][k] offset: i*nk + k */
    movq    -64(%rbp), %rax    /* nk */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -96(%rbp), %r14    /* A */
    vmovsd  (%r14), %xmm2

    /* B[k][j] offset: k*nj + j */
    movq    -56(%rbp), %rax    /* nj */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -104(%rbp), %r15   /* B */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_k_loop_E

.L_reduce_E:
    /* Store to E[i][j] = i*nj + j */
    movq    -56(%rbp), %rax    /* nj */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -88(%rbp), %rdx    /* E */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_mid_j
.L_next_i:
    incq    %rbx
    jmp     .L_outer_i
.L_end_outer_i:
.L_done_first:

    /* ---------- Second pass: F = C * D (nj*nm x nm*nl -> nj*nl) ---------- */
    movq    -56(%rbp), %rax    /* nj */
    imulq   -72(%rbp), %rax    /* nj * nl */
    testq   %rax, %rax
    jle     .L_done_second

    /* Zero F */
    movq    -112(%rbp), %rcx   /* F */
    xorl    %edx, %edx
.L_zero_F:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_F

    xorl    %ebx, %ebx         /* i = 0 */
.L_F_outer_i:
    cmpq    -56(%rbp), %rbx    /* i < nj */
    jge     .L_F_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_F_mid_j:
    cmpq    -72(%rbp), %r12    /* j < nl */
    jge     .L_F_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_F_k_loop:
    cmpq    -80(%rbp), %r13    /* k < nm */
    jge     .L_F_reduce

    /* C[i][k] offset: i*nm + k */
    movq    -80(%rbp), %rax    /* nm */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -120(%rbp), %r14   /* C */
    vmovsd  (%r14), %xmm2

    /* D[k][j] offset: k*nl + j */
    movq    -72(%rbp), %rax    /* nl */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -128(%rbp), %r15   /* D */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_F_k_loop

.L_F_reduce:
    /* Store to F[i][j] = i*nl + j */
    movq    -72(%rbp), %rax    /* nl */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -112(%rbp), %rdx   /* F */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_F_mid_j
.L_F_next_i:
    incq    %rbx
    jmp     .L_F_outer_i
.L_F_end_outer_i:
.L_done_second:

    /* ---------- Third pass: G = E * F (ni*nj x nj*nl -> ni*nl) ---------- */
    movq    -48(%rbp), %rax    /* ni */
    imulq   -72(%rbp), %rax    /* ni * nl */
    testq   %rax, %rax
    jle     .L_done_third

    xorl    %ebx, %ebx         /* i = 0 */
.L_G_outer_i:
    cmpq    -48(%rbp), %rbx    /* i < ni */
    jge     .L_G_end_outer_i
    xorl    %r12d, %r12d       /* j = 0 */
.L_G_mid_j:
    cmpq    -72(%rbp), %r12    /* j < nl */
    jge     .L_G_next_i
    xorl    %r13d, %r13d       /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
.L_G_k_loop:
    cmpq    -56(%rbp), %r13    /* k < nj */
    jge     .L_G_reduce

    /* E[i][k] offset: i*nj + k */
    movq    -56(%rbp), %rax    /* nj */
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (,%rax,8), %r14
    addq    -88(%rbp), %r14    /* E */
    vmovsd  (%r14), %xmm2

    /* F[k][j] offset: k*nl + j */
    movq    -72(%rbp), %rax    /* nl */
    imulq   %r13, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %r15
    addq    -112(%rbp), %r15   /* F */
    vmovsd  (%r15), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %r13
    jmp     .L_G_k_loop

.L_G_reduce:
    /* Store to G[i][j] = i*nl + j */
    movq    -72(%rbp), %rax    /* nl */
    imulq   %rbx, %rax
    addq    %r12, %rax
    leaq    (,%rax,8), %rdx
    addq    -136(%rbp), %rdx   /* G */
    vmovsd  %xmm0, (%rdx)

    incq    %r12
    jmp     .L_G_mid_j
.L_G_next_i:
    incq    %rbx
    jmp     .L_G_outer_i
.L_G_end_outer_i:
.L_done_third:

    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
