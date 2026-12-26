    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
     * r9=E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F,
     * 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
     */
    
    movq    %rdi, %r10        /* ni */
    movq    %rsi, %r11        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* nl */
    movq    %r8,  %r14        /* nm */
    
    /* Load pointers */
    movq    %r9, %r15         /* E */
    movq    16(%rbp), %rax    /* A */
    movq    24(%rbp), %rbx    /* B */
    movq    32(%rbp), %rcx    /* F */
    movq    40(%rbp), %rdx    /* C */
    movq    48(%rbp), %r8     /* D */
    movq    56(%rbp), %r9     /* G */
    
    /* Save pointers to local stack slots */
    /* We'll use regs: rsi for A, rdi for B, r14 for F, 
       r15 for E, and store G on stack */
    pushq   %r9               /* save G on stack at 72(%rbp) after push */
    movq    %rax, %rsi        /* A */
    movq    %rbx, %rdi        /* B */
    /* Now we have: rsi=A, rdi=B, rcx=F, rdx=C, r8=D */
    /* E in r15, G on stack */
    
    /* Step 1: Compute E = A * B  (ni x nj) */
    xorq    %rbx, %rbx        /* i = 0 */
.L_E_i:
    cmpq    %r10, %rbx
    jge     .L_after_E
    xorq    %rax, %rax        /* j = 0 */
.L_E_j:
    cmpq    %r11, %rax
    jge     .L_E_next_i
    /* compute dot product for E[i][j] */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9          /* k = 0 */
.L_E_k:
    cmpq    %r12, %r9
    jge     .L_E_store
    /* A[i*nk + k] */
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    addq    %r9, %rdx
    movsd   (%rsi,%rdx,8), %xmm1
    /* B[k*nj + j] */
    movq    %r9, %rdx
    imulq   %r11, %rdx
    addq    %rax, %rdx
    movsd   (%rdi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .L_E_k
.L_E_store:
    /* store E[i*nj + j] into r15 */
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %rax, %rdx
    movsd   %xmm0, (%r15,%rdx,8)
    incq    %rax
    jmp     .L_E_j
.L_E_next_i:
    incq    %rbx
    jmp     .L_E_i
.L_after_E:

    /* Step 2: Compute F = C * D  (nj x nl) */
    /* C is in rdx, D in r8, F in rcx */
    xorq    %rbx, %rbx        /* i = 0 */
.L_F_i:
    cmpq    %r11, %rbx
    jge     .L_after_F
    xorq    %rax, %rax        /* j = 0 */
.L_F_j:
    cmpq    %r13, %rax
    jge     .L_F_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9          /* m = 0 */
.L_F_m:
    cmpq    %r14, %r9
    jge     .L_F_store
    /* C[i*nm + m] */
    movq    %rbx, %rsi
    imulq   %r14, %rsi
    addq    %r9, %rsi
    movsd   (%rdx,%rsi,8), %xmm1
    /* D[m*nl + j] */
    movq    %r9, %rsi
    imulq   %r13, %rsi
    addq    %rax, %rsi
    movsd   (%r8,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .L_F_m
.L_F_store:
    /* store F[i*nl + j] into rcx */
    movq    %rbx, %rsi
    imulq   %r13, %rsi
    addq    %rax, %rsi
    movsd   %xmm0, (%rcx,%rsi,8)
    incq    %rax
    jmp     .L_F_j
.L_F_next_i:
    incq    %rbx
    jmp     .L_F_i
.L_after_F:

    /* Step 3: G = E * F  (ni x nl) */
    /* E in r15, F in rcx, G from stack at 72(%rbp) */
    xorq    %rbx, %rbx        /* i = 0 */
.L_G_i:
    cmpq    %r10, %rbx
    jge     .done
    xorq    %rax, %rax        /* j = 0 */
.L_G_j:
    cmpq    %r13, %rax
    jge     .L_G_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9          /* k = 0 */
.L_G_k:
    cmpq    %r11, %r9
    jge     .L_G_store
    /* E[i*nj + k] */
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %r9, %rdx
    movsd   (%r15,%rdx,8), %xmm1
    /* F[k*nl + j] */
    movq    %r9, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movsd   (%rcx,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .L_G_k
.L_G_store:
    /* store G[i*nl + j] into stack G pointer */
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movq    72(%rbp), %rsi   /* G pointer */
    movsd   %xmm0, (%rsi,%rdx,8)
    incq    %rax
    jmp     .L_G_j
.L_G_next_i:
    incq    %rbx
    jmp     .L_G_i

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
