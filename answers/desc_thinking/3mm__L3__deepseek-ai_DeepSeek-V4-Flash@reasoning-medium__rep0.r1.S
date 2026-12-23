/* mm3: G = (A*B)*(C*D), using E and F as scratch */
.globl mm3
.type mm3, @function
.text

mm3:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    /* Store arguments in local slots below the saved registers */
    movq %rdi, -48(%rbp)                  /* ni */
    movq %rsi, -56(%rbp)                  /* nj */
    movq %rdx, -64(%rbp)                  /* nk */
    movq %rcx, -72(%rbp)                  /* nl */
    movq %r8, -80(%rbp)                   /* nm */
    movq %r9, -88(%rbp)                   /* E */
    movq 16(%rbp), %rax
    movq %rax, -96(%rbp)                  /* A */
    movq 24(%rbp), %rax
    movq %rax, -104(%rbp)                 /* B */
    movq 32(%rbp), %rax
    movq %rax, -112(%rbp)                 /* F */
    movq 40(%rbp), %rax
    movq %rax, -120(%rbp)                 /* C */
    movq 48(%rbp), %rax
    movq %rax, -128(%rbp)                 /* D */
    movq 56(%rbp), %rax
    movq %rax, -136(%rbp)                 /* G */

    /****************************************************************
     * Compute E = A * B
     * A: ni x nk, B: nk x nj, E: ni x nj
     * Pointers: rbx=A, rsi=B, rdi=E
     * Dimensions: r12=ni, r13=nj, r14=nk
     ****************************************************************/

    movq -96(%rbp), %rbx
    movq -104(%rbp), %rsi
    movq -88(%rbp), %rdi
    movq -48(%rbp), %r12
    movq -56(%rbp), %r13
    movq -64(%rbp), %r14

    xorl %r8d, %r8d                      /* i = 0 */

.Loop_E_i:
    cmpq %r12, %r8
    jge .Loop_E_i_end

    /* A_i = A + i*nk */
    movq %r8, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r10               /* A_i */

    /* E_i = E + i*nj */
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rdi,%rax), %r11               /* E_i */

    xorl %r9d, %r9d                      /* j = 0 */

.Loop_E_j:
    cmpq %r13, %r9
    jge .Loop_E_j_end

    xorpd %xmm0, %xmm0                   /* sum = 0.0 */

    /* B_j = B + j */
    leaq (%rsi,%r9,8), %rcx              /* B_j */

    xorl %edx, %edx                      /* k = 0 */

.Loop_E_k:
    cmpq %r14, %rdx
    jge .Loop_E_k_end

    /* A_i[k] */
    movsd (%r10,%rdx,8), %xmm1

    /* B[k*nj + j] = B_j + k*nj*8 */
    movq %rdx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movsd (%rcx,%rax), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .Loop_E_k

.Loop_E_k_end:
    movsd %xmm0, (%r11,%r9,8)            /* E_i[j] = sum */
    incq %r9
    jmp .Loop_E_j

.Loop_E_j_end:
    incq %r8
    jmp .Loop_E_i

.Loop_E_i_end:

    /****************************************************************
     * Compute F = C * D
     * C: nj x nm, D: nm x nl, F: nj x nl
     * Pointers: rbx=C, rsi=D, rdi=F
     * Dimensions: r13=nj, r14=nm, r15=nl
     ****************************************************************/

    movq -120(%rbp), %rbx                /* C */
    movq -128(%rbp), %rsi                /* D */
    movq -112(%rbp), %rdi                /* F */
    movq -80(%rbp), %r14                 /* nm */
    movq -72(%rbp), %r15                 /* nl */

    xorl %r8d, %r8d                      /* i = 0 */

.Loop_F_i:
    cmpq %r13, %r8                       /* i < nj? */
    jge .Loop_F_i_end

    /* C_i = C + i*nm */
    movq %r8, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r10               /* C_i */

    /* F_i = F + i*nl */
    movq %r8, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rdi,%rax), %r11               /* F_i */

    xorl %r9d, %r9d                      /* j = 0 */

.Loop_F_j:
    cmpq %r15, %r9
    jge .Loop_F_j_end

    xorpd %xmm0, %xmm0                   /* sum = 0.0 */

    /* D_j = D + j */
    leaq (%rsi,%r9,8), %rcx              /* D_j */

    xorl %edx, %edx                      /* k = 0 */

.Loop_F_k:
    cmpq %r14, %rdx
    jge .Loop_F_k_end

    /* C_i[k] */
    movsd (%r10,%rdx,8), %xmm1

    /* D[k*nl + j] = D_j + k*nl*8 */
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    movsd (%rcx,%rax), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .Loop_F_k

.Loop_F_k_end:
    movsd %xmm0, (%r11,%r9,8)            /* F_i[j] = sum */
    incq %r9
    jmp .Loop_F_j

.Loop_F_j_end:
    incq %r8
    jmp .Loop_F_i

.Loop_F_i_end:

    /****************************************************************
     * Compute G = E * F
     * E: ni x nj, F: nj x nl, G: ni x nl
     * Pointers: rbx=E, rsi=F, rdi=G
     * Dimensions: r12=ni, r13=nj, r15=nl
     ****************************************************************/

    movq -88(%rbp), %rbx                 /* E */
    movq -112(%rbp), %rsi                /* F */
    movq -136(%rbp), %rdi                /* G */
    movq -48(%rbp), %r12                 /* ni */
    movq -56(%rbp), %r13                 /* nj */
    movq -72(%rbp), %r15                 /* nl */

    xorl %r8d, %r8d                      /* i = 0 */

.Loop_G_i:
    cmpq %r12, %r8
    jge .Loop_G_i_end

    /* E_i = E + i*nj */
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r10               /* E_i */

    /* G_i = G + i*nl */
    movq %r8, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rdi,%rax), %r11               /* G_i */

    xorl %r9d, %r9d                      /* j = 0 */

.Loop_G_j:
    cmpq %r15, %r9
    jge .Loop_G_j_end

    xorpd %xmm0, %xmm0                   /* sum = 0.0 */

    /* F_j = F + j */
    leaq (%rsi,%r9,8), %rcx              /* F_j */

    xorl %edx, %edx                      /* k = 0 */

.Loop_G_k:
    cmpq %r13, %rdx
    jge .Loop_G_k_end

    /* E_i[k] */
    movsd (%r10,%rdx,8), %xmm1

    /* F[k*nl + j] = F_j + k*nl*8 */
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    movsd (%rcx,%rax), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .Loop_G_k

.Loop_G_k_end:
    movsd %xmm0, (%r11,%r9,8)            /* G_i[j] = sum */
    incq %r9
    jmp .Loop_G_j

.Loop_G_j_end:
    incq %r8
    jmp .Loop_G_i

.Loop_G_i_end:

    /* Epilogue */
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
