/* mm3: matrix multiply with scratch spaces E and F */
.text
.globl mm3
.type mm3, @function

mm3:
    /* Save callee-saved registers */
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          /* alignment */

    /* Arguments:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8  = nm
       r9  = E
       16(%rbp) = A
       24(%rbp) = B
       32(%rbp) = F
       40(%rbp) = C
       48(%rbp) = D
       56(%rbp) = G
    */

    movq  %rdi, %r13        /* ni */
    movq  %rsi, %r14        /* nj */
    movq  %rdx, %r15        /* nk */
    movq  %rcx, %r12        /* nl */
    movq  %r8,  %rbx        /* nm */
    movq  %r9,  %rdi        /* E */
    movq  16(%rbp), %rsi    /* A */
    movq  24(%rbp), %rdx    /* B */
    movq  32(%rbp), %rcx    /* F */
    movq  40(%rbp), %r8     /* C */
    movq  48(%rbp), %r9     /* D */
    movq  56(%rbp), %r10    /* G */

    /* ---- Step 1: E = A * B, dimensions ni x nj ---- */
    xorq  %r11, %r11        /* i = 0 */
.L_E_i_loop:
    cmpq  %r13, %r11
    jge   .L_E_done
    xorq  %rax, %rax        /* j = 0 */
.L_E_j_loop:
    cmpq  %r14, %rax
    jge   .L_E_j_done
    vxorpd %ymm0, %ymm0, %ymm0 /* acc = 0 */
    
    /* Compute offset for E[i][j] = i*nj + j */
    movq  %r11, %rcx
    imulq %r14, %rcx
    addq  %rax, %rcx
    leaq  (%rdi,%rcx,8), %rcx /* address of E[i][j] */
    
    /* Scalar loop for k to avoid alignment issues */
    xorq  %r9, %r9          /* k = 0 */
    xorps %xmm1, %xmm1      /* accumulator */
.L_E_k_loop:
    cmpq  %r15, %r9
    jge   .L_E_k_done
    /* A[i][k] = A + i*nk + k */
    movq  %r11, %rcx
    imulq %r15, %rcx
    addq  %r9, %rcx
    shlq  $3, %rcx
    movsd (%rsi,%rcx), %xmm2   /* A[i][k] */
    /* B[k][j] = B + k*nj + j */
    movq  %r9, %rcx
    imulq %r14, %rcx
    addq  %rax, %rcx
    shlq  $3, %rcx
    movsd (%rdx,%rcx), %xmm3   /* B[k][j] */
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %r9
    jmp   .L_E_k_loop
.L_E_k_done:
    movsd %xmm1, (%rcx)        /* store to E[i][j] */
    incq  %rax
    jmp   .L_E_j_loop
.L_E_j_done:
    incq  %r11
    jmp   .L_E_i_loop
.L_E_done:

    /* ---- Step 2: F = C * D, dimensions nj x nl ---- */
    xorq  %r11, %r11        /* i = 0 */
.L_F_i_loop:
    cmpq  %r14, %r11
    jge   .L_F_done
    xorq  %rax, %rax        /* j = 0 */
.L_F_j_loop:
    cmpq  %r12, %rax
    jge   .L_F_j_done
    vxorpd %ymm0, %ymm0, %ymm0
    
    /* Compute offset for F[i][j] = i*nl + j */
    movq  %r11, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    leaq  (%rcx,%rcx,8), %rcx /* *9 = *8 + *1, but we want *8 */
    shlq  $3, %rcx
    leaq  (%rcx), %rcx
    /* Actually simpler: just use imul */
    movq  %r11, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    leaq  (%rcx,%rcx,8), %rcx /* *9 = *8 + *1 */
    /* Let's do it correctly */
    movq  %r11, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    shlq  $3, %rcx
    leaq  (%rcx), %rcx
    /* Store the address for later */
    pushq %rcx
    
    /* Scalar loop for k */
    xorq  %r9, %r9
    xorps %xmm1, %xmm1
.L_F_k_loop:
    cmpq  %rbx, %r9
    jge   .L_F_k_done
    /* C[i][k] = C + i*nm + k */
    movq  %r11, %rcx
    imulq %rbx, %rcx
    addq  %r9, %rcx
    shlq  $3, %rcx
    movsd (%r8,%rcx), %xmm2
    /* D[k][j] = D + k*nl + j */
    movq  %r9, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    shlq  $3, %rcx
    movsd (%r9,%rcx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %r9
    jmp   .L_F_k_loop
.L_F_k_done:
    popq  %rcx
    movsd %xmm1, (%rcx)   /* store to F[i][j] */
    incq  %rax
    jmp   .L_F_j_loop
.L_F_j_done:
    incq  %r11
    jmp   .L_F_i_loop
.L_F_done:

    /* ---- Step 3: G = E * F, dimensions ni x nl ---- */
    xorq  %r11, %r11        /* i = 0 */
.L_G_i_loop:
    cmpq  %r13, %r11
    jge   .L_G_done
    xorq  %rax, %rax        /* j = 0 */
.L_G_j_loop:
    cmpq  %r12, %rax
    jge   .L_G_j_done
    vxorpd %ymm0, %ymm0, %ymm0
    
    /* Compute offset for G[i][j] = i*nl + j */
    movq  %r11, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    shlq  $3, %rcx
    pushq %rcx
    
    /* Scalar loop for k */
    xorq  %r9, %r9
    xorps %xmm1, %xmm1
.L_G_k_loop:
    cmpq  %r14, %r9
    jge   .L_G_k_done
    /* E[i][k] = E + i*nj + k */
    movq  %r11, %rcx
    imulq %r14, %rcx
    addq  %r9, %rcx
    shlq  $3, %rcx
    movsd (%rdi,%rcx), %xmm2
    /* F[k][j] = F + k*nl + j */
    movq  %r9, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    shlq  $3, %rcx
    movsd (%rcx), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %r9
    jmp   .L_G_k_loop
.L_G_k_done:
    popq  %rcx
    movsd %xmm1, (%r10,%rcx)   /* store to G[i][j] */
    incq  %rax
    jmp   .L_G_j_loop
.L_G_j_done:
    incq  %r11
    jmp   .L_G_i_loop
.L_G_done:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm3, .-mm3
