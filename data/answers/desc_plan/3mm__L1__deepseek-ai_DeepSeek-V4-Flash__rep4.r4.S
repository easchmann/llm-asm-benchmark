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
    
    /* Save arguments in callee-saved registers */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %rbp          /* nl */
    movq %r8, %rbx           /* nm */
    movq %r9, %r15           /* E */
    
    /* Load stack arguments */
    movq 64(%rsp), %rax      /* A */
    movq %rax, 0(%rsp)
    movq 72(%rsp), %rax      /* B */
    movq %rax, 8(%rsp)
    movq 80(%rsp), %rax      /* F */
    movq %rax, 16(%rsp)
    movq 88(%rsp), %rax      /* C */
    movq %rax, 24(%rsp)
    movq 96(%rsp), %rax      /* D */
    movq %rax, 32(%rsp)
    movq 104(%rsp), %rax     /* G */
    movq %rax, 40(%rsp)
    
    /* ============ Phase 1: E = A*B ============ */
    /* for i in 0..ni-1 */
    xorq %r8, %r8            /* i */
.L1_i:
    cmpq %r12, %r8
    jge .L1_done
    
    /* for j in 0..nj-1 */
    xorq %r9, %r9            /* j */
.L1_j:
    cmpq %r13, %r9
    jge .L1_j_done
    
    /* compute E[i][j] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    leaq (%r15,%rax,8), %r10  /* ptr to E[i][j] */
    xorpd %xmm0, %xmm0
    
    /* for k in 0..nk-1 */
    xorq %r11, %r11          /* k */
.L1_k:
    cmpq %r14, %r11
    jge .L1_store
    
    /* A[i][k] */
    movq 0(%rsp), %rdi
    movq %r8, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1
    
    /* B[k][j] */
    movq 8(%rsp), %rdi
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
    
    /* ============ Phase 2: F = C*D ============ */
    /* for i in 0..nj-1 */
    xorq %r8, %r8            /* i */
.L2_i:
    cmpq %r13, %r8
    jge .L2_done
    
    /* for j in 0..nl-1 */
    xorq %r9, %r9            /* j */
.L2_j:
    cmpq %rbp, %r9
    jge .L2_j_done
    
    /* compute F[i][j] */
    movq 16(%rsp), %rax      /* F */
    movq %r8, %rdx
    imulq %rbp, %rdx
    addq %r9, %rdx
    leaq (%rax,%rdx,8), %r10  /* ptr to F[i][j] */
    xorpd %xmm0, %xmm0
    
    /* for k in 0..nm-1 */
    xorq %r11, %r11          /* k */
.L2_k:
    cmpq %rbx, %r11
    jge .L2_store
    
    /* C[i][k] */
    movq 24(%rsp), %rdi
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1
    
    /* D[k][j] */
    movq 32(%rsp), %rdi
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
    
    /* ============ Phase 3: G = E*F ============ */
    /* for i in 0..ni-1 */
    xorq %r8, %r8            /* i */
.L3_i:
    cmpq %r12, %r8
    jge .L3_done
    
    /* for j in 0..nl-1 */
    xorq %r9, %r9            /* j */
.L3_j:
    cmpq %rbp, %r9
    jge .L3_j_done
    
    /* compute G[i][j] */
    movq 40(%rsp), %rax      /* G */
    movq %r8, %rdx
    imulq %rbp, %rdx
    addq %r9, %rdx
    leaq (%rax,%rdx,8), %r10  /* ptr to G[i][j] */
    xorpd %xmm0, %xmm0
    
    /* for k in 0..nj-1 */
    xorq %r11, %r11          /* k */
.L3_k:
    cmpq %r13, %r11
    jge .L3_store
    
    /* E[i][k] */
    movq %r15, %rdi
    movq %r8, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm1
    
    /* F[k][j] */
    movq 16(%rsp), %rdi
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
