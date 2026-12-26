    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* Save dimensions and E in callee-saved registers */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %rbp          /* nl */
    movq %r8, %rbx           /* nm */
    movq %r9, %r15           /* E */

    /* ============ Phase 1: E = A * B ============ */
    xorq %r8, %r8            /* i */
.L1_i:
    cmpq %r12, %r8
    jge .L1_done

    xorq %r9, %r9            /* j */
.L1_j:
    cmpq %r13, %r9
    jge .L1_j_done

    /* E[i][j] address */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    leaq (%r15,%rax,8), %r10
    xorpd %xmm0, %xmm0

    xorq %r11, %r11          /* k */
.L1_k:
    cmpq %r14, %r11
    jge .L1_store

    /* A[i][k] */
    movq 64(%rsp), %rdi      /* A */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1

    /* B[k][j] */
    movq 72(%rsp), %rdi      /* B */
    movq %r11, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rdi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L1_k

.L1_store:
    movsd %xmm0, (%r10)
    incq %r9
    jmp .L1_j

.L1_j_done:
    incq %r8
    jmp .L1_i

.L1_done:

    /* ============ Phase 2: F = C * D ============ */
    xorq %r8, %r8            /* i (nj rows) */
.L2_i:
    cmpq %r13, %r8
    jge .L2_done

    xorq %r9, %r9            /* j (nl cols) */
.L2_j:
    cmpq %rbp, %r9
    jge .L2_j_done

    /* F[i][j] address */
    movq 80(%rsp), %rdi      /* F */
    movq %r8, %rax
    imulq %rbp, %rax
    addq %r9, %rax
    leaq (%rdi,%rax,8), %r10
    xorpd %xmm0, %xmm0

    xorq %r11, %r11          /* k (nm) */
.L2_k:
    cmpq %rbx, %r11
    jge .L2_store

    /* C[i][k] */
    movq 88(%rsp), %rdi      /* C */
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1

    /* D[k][j] */
    movq 96(%rsp), %rdi      /* D */
    movq %r11, %rax
    imulq %rbp, %rax
    addq %r9, %rax
    movsd (%rdi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L2_k

.L2_store:
    movsd %xmm0, (%r10)
    incq %r9
    jmp .L2_j

.L2_j_done:
    incq %r8
    jmp .L2_i

.L2_done:

    /* ============ Phase 3: G = E * F ============ */
    xorq %r8, %r8            /* i */
.L3_i:
    cmpq %r12, %r8
    jge .L3_done

    xorq %r9, %r9            /* j (nl) */
.L3_j:
    cmpq %rbp, %r9
    jge .L3_j_done

    /* G[i][j] address */
    movq 104(%rsp), %rdi     /* G */
    movq %r8, %rax
    imulq %rbp, %rax
    addq %r9, %rax
    leaq (%rdi,%rax,8), %r10
    xorpd %xmm0, %xmm0

    xorq %r11, %r11          /* k (nj) */
.L3_k:
    cmpq %r13, %r11
    jge .L3_store

    /* E[i][k] */
    movq %r15, %rdi          /* E */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1

    /* F[k][j] */
    movq 80(%rsp), %rdi      /* F */
    movq %r11, %rax
    imulq %rbp, %rax
    addq %r9, %rax
    movsd (%rdi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L3_k

.L3_store:
    movsd %xmm0, (%r10)
    incq %r9
    jmp .L3_j

.L3_j_done:
    incq %r8
    jmp .L3_i

.L3_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, . - mm3
