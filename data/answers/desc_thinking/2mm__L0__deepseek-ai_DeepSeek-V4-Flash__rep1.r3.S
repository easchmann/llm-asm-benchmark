    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           /* Align stack to 16 bytes */

    /* Arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl
       Stack: 8(%rsp) = alpha, 16(%rsp) = beta, 24(%rsp) = tmp,
               32(%rsp) = A, 40(%rsp) = B, 48(%rsp) = C, 56(%rsp) = D
    */
    movsd 8(%rsp), %xmm6    /* alpha */
    movsd 16(%rsp), %xmm7   /* beta */

    movq 24(%rsp), %r8      /* tmp */
    movq 32(%rsp), %r9      /* A */
    movq 40(%rsp), %r10     /* B */
    movq 48(%rsp), %r11     /* C */
    movq 56(%rsp), %rbx     /* D */

    /* Save sizes in callee-saved registers */
    movq %rdi, %r12         /* ni */
    movq %rsi, %r13         /* nj */
    movq %rdx, %r14         /* nk */
    movq %rcx, %r15         /* nl */

    /* ---- First loop: tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j] ---- */
    xorl %ebp, %ebp         /* i = 0 */
L1_outer:
    cmpq %r12, %rbp
    jge L1_done

    /* tmp row offset for i = i*nj */
    movq %rbp, %rax
    imulq %r13, %rax        /* i*nj */
    movq %rax, %rsi         /* save tmp row offset */

    /* A row offset = i*nk */
    movq %rbp, %rax
    imulq %r14, %rax        /* i*nk */
    movq %rax, %rdi         /* save A row offset */

    /* j = 0 */
    xorl %ecx, %ecx         /* j = 0 */
L1_inner_j:
    cmpq %r13, %rcx
    jge L1_inner_j_done

    /* tmp index = tmp_row_offset + j */
    movq %rsi, %rax
    addq %rcx, %rax
    movq %rax, %rbp         /* save tmp index */

    /* init accumulator to 0 */
    xorpd %xmm0, %xmm0

    /* k loop */
    xorl %edx, %edx         /* k = 0 */
L1_k:
    cmpq %r14, %rdx
    jge L1_k_done

    /* A[i*nk+k] = A[rdi + k] */
    movq %rdi, %rax
    addq %rdx, %rax
    movsd (%r9,%rax,8), %xmm1     /* A val */

    /* B[k*nj+j] = B[rdx*nj + rcx] */
    movq %rdx, %rax
    imulq %r13, %rax        /* k*nj */
    addq %rcx, %rax
    movsd (%r10,%rax,8), %xmm2    /* B val */

    /* tmp += alpha * A * B */
    mulsd %xmm1, %xmm2      /* A*B */
    mulsd %xmm6, %xmm2      /* alpha*A*B */
    addsd %xmm2, %xmm0      /* accumulate */

    incq %rdx
    jmp L1_k

L1_k_done:
    /* Store tmp[i*nj+j] */
    movq %rbp, %rax
    movsd %xmm0, (%r8,%rax,8)

    incq %rcx
    jmp L1_inner_j

L1_inner_j_done:
    incq %rbp
    jmp L1_outer

L1_done:

    /* ---- Second loop: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j] ---- */
    xorl %ebp, %ebp         /* i = 0 */
L2_outer:
    cmpq %r12, %rbp
    jge L2_done

    /* D row offset = i*nl */
    movq %rbp, %rax
    imulq %r15, %rax        /* i*nl */
    movq %rax, %rsi         /* save D row offset */

    /* tmp row offset = i*nj */
    movq %rbp, %rax
    imulq %r13, %rax        /* i*nj */
    movq %rax, %rdi         /* save tmp row offset */

    /* j = 0 */
    xorl %ecx, %ecx         /* j = 0 */
L2_inner_j:
    cmpq %r15, %rcx
    jge L2_inner_j_done

    /* D index = D_row_offset + j */
    movq %rsi, %rax
    addq %rcx, %rax
    movq %rax, %rbp         /* save D index */

    /* Start with beta*D[i][j] */
    movsd (%rbx,%rax,8), %xmm0
    mulsd %xmm7, %xmm0

    /* sum over k (0..nj-1) */
    xorl %edx, %edx         /* k = 0 */
L2_k:
    cmpq %r13, %rdx
    jge L2_k_done

    /* tmp[i*nj+k] = tmp[rdi + rdx] */
    movq %rdi, %rax
    addq %rdx, %rax
    movsd (%r8,%rax,8), %xmm1   /* tmp val */

    /* C[k*nl + j] = C[rdx*nl + rcx] */
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movsd (%r11,%rax,8), %xmm2  /* C val */

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp L2_k

L2_k_done:
    /* Store back to D */
    movq %rbp, %rax
    movsd %xmm0, (%rbx,%rax,8)

    incq %rcx
    jmp L2_inner_j

L2_inner_j_done:
    incq %rbp
    jmp L2_outer

L2_done:

    /* Restore callee-saved registers */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
