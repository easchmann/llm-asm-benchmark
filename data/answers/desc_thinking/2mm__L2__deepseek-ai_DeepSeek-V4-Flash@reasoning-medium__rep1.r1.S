.text
.globl mm2

mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    /* Save arguments */
    movq %rdi, %r13          /* ni */
    movq %rsi, %r12          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */
    movq %r8, -48(%rbp)      /* tmp */
    movq %r9, -56(%rbp)      /* A */
    movq 16(%rbp), %rax
    movq %rax, -64(%rbp)     /* B */
    movq 24(%rbp), %rax
    movq %rax, -72(%rbp)     /* C */
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)     /* D */
    vmovsd %xmm0, -88(%rbp)  /* alpha */
    vmovsd %xmm1, -96(%rbp)  /* beta */

    /* Step 1: tmp = alpha * A * B */
    xorl %ebx, %ebx          /* i = 0 */
.L1_i:
    cmpq %r13, %rbx
    jge .L1_done_i

    /* rsi = A_row = A + i * nk */
    movq -56(%rbp), %rax
    movq %rbx, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %rsi

    /* rdi = tmp_row = tmp + i * nj */
    movq -48(%rbp), %rax
    movq %rbx, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %rdi

    xorl %edx, %edx          /* j = 0 */
.L1_j:
    cmpq %r12, %rdx
    jge .L1_next_i

    vxorpd %xmm2, %xmm2, %xmm2   /* sum = 0.0 */

    /* rax points to A[i][k], r9 points to B[k][j] */
    movq %rsi, %rax
    movq -64(%rbp), %rcx
    leaq (%rcx,%rdx,8), %r9

    xorl %r8d, %r8d          /* k = 0 */
.L1_k:
    cmpq %r14, %r8
    jge .L1_k_done

    movsd (%rax), %xmm0      /* A[i][k] */
    movsd (%r9), %xmm1       /* B[k][j] */
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    addq $8, %rax            /* next k */
    leaq (%r9,%r12,8), %r9   /* next B row */
    incq %r8
    jmp .L1_k
.L1_k_done:

    /* tmp[i][j] = alpha * sum */
    movsd -88(%rbp), %xmm0   /* alpha */
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rdi,%rdx,8)

    incq %rdx
    jmp .L1_j
.L1_next_i:
    incq %rbx
    jmp .L1_i
.L1_done_i:

    /* Step 2: D = tmp * C + beta * D */
    xorl %ebx, %ebx          /* i = 0 */
.L2_i:
    cmpq %r13, %rbx
    jge .L2_done_i

    /* rsi = tmp_row = tmp + i * nj */
    movq -48(%rbp), %rax
    movq %rbx, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %rsi

    /* rdi = D_row = D + i * nl */
    movq -80(%rbp), %rax
    movq %rbx, %rcx
    imulq %r15, %rcx
    leaq (%rax,%rcx,8), %rdi

    xorl %edx, %edx          /* l = 0 */
.L2_l:
    cmpq %r15, %rdx
    jge .L2_next_i

    vxorpd %xmm2, %xmm2, %xmm2   /* sum = 0.0 */

    movq %rsi, %r8           /* r8 = tmp_row pointer */
    movq -72(%rbp), %rax
    leaq (%rax,%rdx,8), %r9  /* r9 = C + l (j = 0) */

    xorl %ecx, %ecx          /* j = 0 */
.L2_j:
    cmpq %r12, %rcx
    jge .L2_j_done

    movsd (%r8), %xmm0       /* tmp[i][j] */
    movsd (%r9), %xmm1       /* C[j][l] */
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    addq $8, %r8             /* next j in tmp row */
    leaq (%r9,%r15,8), %r9   /* next C row */
    incq %rcx
    jmp .L2_j
.L2_j_done:

    /* D[i][l] = beta * D[i][l] + sum */
    movsd (%rdi,%rdx,8), %xmm0
    movsd -96(%rbp), %xmm1   /* beta */
    mulsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rdi,%rdx,8)

    incq %rdx
    jmp .L2_l
.L2_next_i:
    incq %rbx
    jmp .L2_i
.L2_done_i:

    /* Epilogue */
    vzeroupper
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
