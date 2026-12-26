/* mm3: computes E = A*B, F = C*D, G = E*F */
.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* save sizes */
    movq %rdi, %rbx   /* ni */
    movq %rsi, %r12   /* nj */
    movq %rdx, %r13   /* nk */
    movq %rcx, %r14   /* nl */
    movq %r8, %r15    /* nm */

    /* save pointer arguments */
    movq %r9, -56(%rbp)        /* E */
    movq 16(%rbp), %rax
    movq %rax, -8(%rbp)        /* A */
    movq 24(%rbp), %rax
    movq %rax, -16(%rbp)       /* B */
    movq 32(%rbp), %rax
    movq %rax, -24(%rbp)       /* F */
    movq 40(%rbp), %rax
    movq %rax, -32(%rbp)       /* C */
    movq 48(%rbp), %rax
    movq %rax, -40(%rbp)       /* D */
    movq 56(%rbp), %rax
    movq %rax, -48(%rbp)       /* G */

    /* ---------- E = A*B ---------- */
    movq $0, %rdi               /* i = 0 */
.L_E_i:
    cmpq %rbx, %rdi
    jge .L_E_done

    movq $0, %rsi               /* j = 0 */
.L_E_j:
    cmpq %r12, %rsi
    jge .L_E_i_next

    xorpd %xmm0, %xmm0          /* sum = 0.0 */
    movq $0, %rdx               /* k = 0 */
.L_E_k:
    cmpq %r13, %rdx
    jge .L_E_k_done

    /* a = A[i*nk + k] */
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq -8(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm1

    /* b = B[k*nj + j] */
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -16(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_E_k

.L_E_k_done:
    /* E[i*nj + j] = sum */
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -56(%rbp), %rcx
    addq %rcx, %rax
    movsd %xmm0, (%rax)

    incq %rsi
    jmp .L_E_j

.L_E_i_next:
    incq %rdi
    jmp .L_E_i
.L_E_done:

    /* ---------- F = C*D ---------- */
    movq $0, %rdi               /* i = 0 (for rows of C) */
.L_F_i:
    cmpq %r12, %rdi             /* i < nj */
    jge .L_F_done

    movq $0, %rsi               /* j = 0 (columns of D / F) */
.L_F_j:
    cmpq %r14, %rsi             /* j < nl */
    jge .L_F_i_next

    xorpd %xmm0, %xmm0
    movq $0, %rdx               /* k = 0 (inner nm) */
.L_F_k:
    cmpq %r15, %rdx
    jge .L_F_k_done

    /* c = C[i*nm + k] */
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq -32(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm1

    /* d = D[k*nl + j] */
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -40(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_F_k

.L_F_k_done:
    /* F[i*nl + j] = sum */
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -24(%rbp), %rcx
    addq %rcx, %rax
    movsd %xmm0, (%rax)

    incq %rsi
    jmp .L_F_j

.L_F_i_next:
    incq %rdi
    jmp .L_F_i
.L_F_done:

    /* ---------- G = E*F ---------- */
    movq $0, %rdi               /* i = 0 (for rows of E/G) */
.L_G_i:
    cmpq %rbx, %rdi
    jge .L_G_done

    movq $0, %rsi               /* j = 0 (columns of F/G) */
.L_G_j:
    cmpq %r14, %rsi
    jge .L_G_i_next

    xorpd %xmm0, %xmm0
    movq $0, %rdx               /* k = 0 (inner nj) */
.L_G_k:
    cmpq %r12, %rdx
    jge .L_G_k_done

    /* e = E[i*nj + k] */
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq -56(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm1

    /* f = F[k*nl + j] */
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -24(%rbp), %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_G_k

.L_G_k_done:
    /* G[i*nl + j] = sum */
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq -48(%rbp), %rcx
    addq %rcx, %rax
    movsd %xmm0, (%rax)

    incq %rsi
    jmp .L_G_j

.L_G_i_next:
    incq %rdi
    jmp .L_G_i
.L_G_done:

    /* epilogue */
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
