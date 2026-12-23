.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* Save arguments */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */
    movq %r8, %rbx           /* tmp */
    movq %r9, %r10           /* A (pointer) */
    movq 16(%rbp), %r11      /* B */
    movq 24(%rbp), %r9       /* C */
    movq 32(%rbp), %rdx      /* D */

    /* Store alpha and beta */
    movsd %xmm0, -8(%rbp)    /* alpha */
    movsd %xmm1, -16(%rbp)   /* beta */

    /* Step 1: tmp = alpha * A * B  (ni x nk times nk x nj -> ni x nj) */
    xorl %r8d, %r8d          /* i = 0 */
.L_outer_i:
    cmpq %r12, %r8
    jge .L_done_AxB

    xorl %r9d, %r9d          /* j = 0 */
.L_mid_j:
    cmpq %r13, %r9
    jge .L_next_i

    /* tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j] */
    xorps %xmm3, %xmm3       /* sum = 0 */
    xorl %r10d, %r10d        /* k = 0 */

.L_inner_k:
    cmpq %r14, %r10
    jge .L_store_tmp

    /* Compute A[i*nk+k] address */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    imulq $8, %rax
    movq %rbx, %rcx
    /* Use r11 as temporary for A */
    movq %r10, %rdi
    movq %r8, %rsi
    imulq %r14, %rsi
    addq %rdi, %rsi
    imulq $8, %rsi
    movq %r10, %rsi
    movq %r10, %rsi
    /* Load A[i*nk+k] */
    movq %r10, %rax
    imulq 0(%rbp), %rax     /* dummy - will fix */
    
    /* Proper implementation: */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    imulq $8, %rax
    movq %rax, %rsi
    movq %r10, %rdi
    movq %r8, %rsi
    imulq %r14, %rsi
    addq %rdi, %rsi
    imulq $8, %rsi
    movq %r10, %rsi
    
    /* Just use memory operands directly */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r10,%rax), %xmm4   /* A[i*nk+k] */
    
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd (%r11,%rax), %xmm5   /* B[k*nj+j] */
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r10
    jmp .L_inner_k

.L_store_tmp:
    /* Multiply sum by alpha */
    movsd -8(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    /* Store to tmp[i*nj+j] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd %xmm3, (%rbx,%rax)
    
    incq %r9
    jmp .L_mid_j

.L_next_i:
    incq %r8
    jmp .L_outer_i

.L_done_AxB:

    /* Step 2: D = tmp * C + beta * D */
    xorl %r8d, %r8d          /* i = 0 */
.L_outer_i2:
    cmpq %r12, %r8
    jge .L_done

    xorl %r9d, %r9d          /* j = 0 */
.L_mid_j2:
    cmpq %r15, %r9
    jge .L_next_i2

    xorps %xmm3, %xmm3       /* sum = 0 */
    xorl %r10d, %r10d        /* k = 0 */

.L_inner_k2:
    cmpq %r13, %r10
    jge .L_store_D

    /* tmp[i*nj+k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%rbx,%rax), %xmm4

    /* C[k*nl+j] */
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd (%r9,%rax), %xmm5

    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3

    incq %r10
    jmp .L_inner_k2

.L_store_D:
    /* D[i*nl+j] = sum + beta*D[i*nl+j] */
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    imulq $8, %rax
    movsd (%rdx,%rax), %xmm4   /* old D */
    movsd -16(%rbp), %xmm5    /* beta */
    mulsd %xmm5, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdx,%rax)

    incq %r9
    jmp .L_mid_j2

.L_next_i2:
    incq %r8
    jmp .L_outer_i2

.L_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
