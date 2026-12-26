    .text
    .globl mm3
    .type mm3, @function
    .align 16

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $64, %rsp

    /*
     * Save arguments to local stack slots:
     * [rsp+0]  = ni
     * [rsp+8]  = nj
     * [rsp+16] = nk
     * [rsp+24] = nl
     * [rsp+32] = nm
     * [rsp+40] = E
     * [rsp+48] = A
     * [rsp+56] = B
     * [rsp+64] = C
     * [rsp+72] = D
     * [rsp+80] = F
     * [rsp+88] = G
     */
    movq    %rdi, (%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)
    movq    %r11, 48(%rsp)   /* A is in r11? No, let me check System V */
    
    /* Wait, I need to double check System V ABI for x86-64:
       1st: rdi
       2nd: rsi
       3rd: rdx
       4th: rcx
       5th: r8
       6th: r9
       7th: stack
       8th: stack
       9th: stack
       10th: stack
       11th: stack
    */
    /* So:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8  = nm
       r9  = E
       [rbp+8]  = A (7th arg)
       [rbp+16] = B (8th arg)
       [rbp+24] = C (9th arg)
       [rbp+32] = D (10th arg)
       [rbp+40] = F (11th arg)
       [rbp+48] = G (12th arg)
    */
    
    /* I made an error above. Let me fix the argument saving.
       The first 6 args are in registers.
       A was already in r11? No, r11 is a callee-saved register that we pushed.
       We need to reload from stack for A, B, C, D, F, G.
       
       Actually, wait. In the original code I used r11 as a temporary.
       But r11 was pushed on the stack. The arguments A-G are on the stack
       at [rbp+8], [rbp+16], etc.
       
       Let me redo the saving properly.
    */
    movq    %rdi, (%rsp)       /* ni */
    movq    %rsi, 8(%rsp)      /* nj */
    movq    %rdx, 16(%rsp)     /* nk */
    movq    %rcx, 24(%rsp)     /* nl */
    movq    %r8,  32(%rsp)     /* nm */
    movq    %r9,  40(%rsp)     /* E */
    movq    8(%rbp),  48(%rsp) /* A */
    movq    16(%rbp), 56(%rsp) /* B */
    movq    24(%rbp), 64(%rsp) /* C */
    movq    32(%rbp), 72(%rsp) /* D */
    movq    40(%rbp), 80(%rsp) /* F */
    movq    48(%rbp), 88(%rsp) /* G */

    /* ============ E = A * B ============ */
    /* E[i][j] = sum_k A[i][k] * B[k][j] */
    /* A is ni x nk, B is nk x nj, E is ni x nj */
    movq    (%rsp), %rax        /* rax = ni */
    xorl    %r8d, %r8d         /* r8 = i = 0 */
.Lloop_i_E:
    cmpq    %rax, %r8
    jge     .Ldone_E
    movq    8(%rsp), %rcx      /* rcx = nj */
    xorl    %r9d, %r9d         /* r9 = j = 0 */
.Lloop_j_E:
    cmpq    %rcx, %r9
    jge     .Lnext_i_E
    /* Compute E[i][j] */
    /* A[i][k] for k=0..nk-1 */
    movq    16(%rsp), %r10     /* r10 = nk */
    movq    %r8, %r11
    imulq   %r10, %r11         /* r11 = i*nk */
    salq    $3, %r11           /* r11 = i*nk*8 */
    movq    48(%rsp), %r12
    addq    %r11, %r12         /* r12 = &A[i][0] */
    
    /* B[k][j] = B + k*nj*8 + j*8 */
    movq    8(%rsp), %r10      /* r10 = nj */
    movq    %r9, %r13
    salq    $3, %r13           /* r13 = j*8 */
    movq    56(%rsp), %r14
    /* r14 = B, r13 = j*8, r10 = nj */
    
    xorps   %xmm0, %xmm0       /* sum = 0 */
    xorl    %r15d, %r15d       /* r15 = k = 0 */
.Lloop_k_E:
    movq    16(%rsp), %rax     /* rax = nk */
    cmpq    %rax, %r15
    jge     .Lstore_E
    /* A[i][k] is at r12 + k*8 */
    movq    %r15, %rax
    salq    $3, %rax           /* rax = k*8 */
    movsd   (%r12, %rax), %xmm1
    /* B[k][j] = B + k*nj*8 + j*8 = r14 + k*nj*8 + r13 */
    movq    %r15, %rax
    imulq   %r10, %rax         /* rax = k*nj */
    salq    $3, %rax           /* rax = k*nj*8 */
    addq    %r13, %rax         /* rax = k*nj*8 + j*8 */
    movsd   (%r14, %rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r15
    jmp     .Lloop_k_E
.Lstore_E:
    /* Store E[i][j] = xmm0 */
    /* E[i][j] = E + i*nj*8 + j*8 */
    movq    8(%rsp), %rax      /* rax = nj */
    movq    %r8, %rbx
    imulq   %rax, %rbx         /* rbx = i*nj */
    salq    $3, %rbx           /* rbx = i*nj*8 */
    addq    %r13, %rbx         /* rbx = i*nj*8 + j*8 */
    movq    40(%rsp), %rax     /* rax = E */
    movsd   %xmm0, (%rax, %rbx)
.Lnext_i_E:
    incq    %r8
    jmp     .Lloop_i_E
.Ldone_E:

    /* ============ F = C * D ============ */
    /* F[i][j] = sum_k C[i][k] * D[k][j] */
    /* C is nj x nm, D is nm x nl, F is nj x nl */
    movq    8(%rsp), %rax      /* rax = nj */
    xorl    %r8d, %r8d         /* r8 = i = 0 */
.Lloop_i_F:
    cmpq    %rax, %r8
    jge     .Ldone_F
    movq    24(%rsp), %rcx     /* rcx = nl */
    xorl    %r9d, %r9d         /* r9 = j = 0 */
.Lloop_j_F:
    cmpq    %rcx, %r9
    jge     .Lnext_i_F
    /* F[i][j] = sum_k C[i][k] * D[k][j] */
    /* C[i][k]: C is nj x nm, so C[i][k] = C[i*nm + k] */
    movq    32(%rsp), %r10     /* r10 = nm */
    movq    %r8, %r11
    imulq   %r10, %r11         /* r11 = i*nm */
    salq    $3, %r11           /* r11 = i*nm*8 */
    movq    64(%rsp), %r12
    addq    %r11, %r12         /* r12 = &C[i][0] */
    
    /* D[k][j]: D is nm x nl, D[k][j] = D[k*nl + j] */
    movq    24(%rsp), %r10     /* r10 = nl */
    movq    %r9, %r13
    salq    $3, %r13           /* r13 = j*8 */
    movq    72(%rsp), %r14
    /* r14 = D, r13 = j*8, r10 = nl */
    
    xorps   %xmm0, %xmm0
    xorl    %r15d, %r15d
.Lloop_k_F:
    movq    32(%rsp), %rax     /* rax = nm */
    cmpq    %rax, %r15
    jge     .Lstore_F
    movq    %r15, %rax
    salq    $3, %rax
    movsd   (%r12, %rax), %xmm1
    movq    %r15, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%r14, %rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r15
    jmp     .Lloop_k_F
.Lstore_F:
    /* F[i][j] = F + i*nl*8 + j*8 */
    movq    24(%rsp), %rax     /* rax = nl */
    movq    %r8, %rbx
    imulq   %rax, %rbx
    salq    $3, %rbx
    addq    %r13, %rbx
    movq    80(%rsp), %rax     /* rax = F */
    movsd   %xmm0, (%rax, %rbx)
.Lnext_i_F:
    incq    %r8
    jmp     .Lloop_i_F
.Ldone_F:

    /* ============ G = E * F ============ */
    /* G[i][j] = sum_k E[i][k] * F[k][j] */
    /* E is ni x nj, F is nj x nl, G is ni x nl */
    movq    (%rsp), %rax       /* rax = ni */
    xorl    %r8d, %r8d
.Lloop_i_G:
    cmpq    %rax, %r8
    jge     .Ldone_G
    movq    24(%rsp), %rcx     /* rcx = nl */
    xorl    %r9d, %r9d
.Lloop_j_G:
    cmpq    %rcx, %r9
    jge     .Lnext_i_G
    /* G[i][j] = sum_k E[i][k] * F[k][j] */
    /* E[i][k]: E is ni x nj, E[i][k] = E[i*nj + k] */
    movq    8(%rsp), %r10      /* r10 = nj */
    movq    %r8, %r11
    imulq   %r10, %r11
    salq    $3, %r11
    movq    40(%rsp), %r12
    addq    %r11, %r12         /* r12 = &E[i][0] */
    
    /* F[k][j]: F is nj x nl, F[k][j] = F[k*nl + j] */
    movq    24(%rsp), %r10     /* r10 = nl */
    movq    %r9, %r13
    salq    $3, %r13
    movq    80(%rsp), %r14
    /* r14 = F, r13 = j*8, r10 = nl */
    
    xorps   %xmm0, %xmm0
    xorl    %r15d, %r15d
.Lloop_k_G:
    movq    8(%rsp), %rax      /* rax = nj */
    cmpq    %rax, %r15
    jge     .Lstore_G
    movq    %r15, %rax
    salq    $3, %rax
    movsd   (%r12, %rax), %xmm1
    movq    %r15, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%r14, %rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r15
    jmp     .Lloop_k_G
.Lstore_G:
    /* G[i][j] = G + i*nl*8 + j*8 */
    movq    24(%rsp), %rax     /* rax = nl */
    movq    %r8, %rbx
    imulq   %rax, %rbx
    salq    $3, %rbx
    addq    %r13, %rbx
    movq    88(%rsp), %rax     /* rax = G */
    movsd   %xmm0, (%rax, %rbx)
.Lnext_i_G:
    incq    %r8
    jmp     .Lloop_i_G
.Ldone_G:

    /* Epilogue */
    addq    $64, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm3, .-mm3
