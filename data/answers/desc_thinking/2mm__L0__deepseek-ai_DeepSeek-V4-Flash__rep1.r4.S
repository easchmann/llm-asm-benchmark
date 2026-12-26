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

    /* Arguments on stack (after 6 pushes = 48 bytes):
       Original stack pointer was at "before push" position.
       After 6 pushes, rsp points to last pushed value.
       The 7th argument (alpha) is at 8(%rsp) after pushes? No - 
       before the pushes, the return address is at 0(%rsp).
       After pushes, return address is at 48(%rsp) relative to new rsp.
       The 7th argument (alpha) is at 56(%rsp) relative to new rsp.
    */
    movsd 56(%rsp), %xmm6    /* alpha */
    movsd 64(%rsp), %xmm7    /* beta */
    movq 72(%rsp), %r8       /* tmp */
    movq 80(%rsp), %r9       /* A */
    movq 88(%rsp), %r10      /* B */
    movq 96(%rsp), %r11      /* C */
    movq 104(%rsp), %rbx     /* D */

    /* Save sizes */
    movq %rdi, %r12         /* ni */
    movq %rsi, %r13         /* nj */
    movq %rdx, %r14         /* nk */
    movq %rcx, %r15         /* nl */

    /* ---- First loop: tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j] ---- */
    /* Use rbp as i */
    xorl %ebp, %ebp         /* i = 0 */
L1_outer:
    cmpq %r12, %rbp
    jge L1_done

    /* tmp row offset for i = i*nj */
    movq %rbp, %rax
    imulq %r13, %rax        /* i*nj */
    movq %rax, %rsi         /* tmp_row_offset */

    /* A row offset = i*nk */
    movq %rbp, %rax
    imulq %r14, %rax        /* i*nk */
    movq %rax, %rdi         /* A_row_offset */

    /* j loop */
    xorl %ecx, %ecx         /* j = 0 */
L1_j:
    cmpq %r13, %rcx
    jge L1_j_done

    /* tmp index = tmp_row_offset + j */
    movq %rsi, %rax
    addq %rcx, %rax
    movq %rax, %rsi         /* tmp_index - reuse rsi */

    /* accumulator = 0 */
    xorpd %xmm0, %xmm0

    /* k loop */
    xorl %edx, %edx         /* k = 0 */
L1_k:
    cmpq %r14, %rdx
    jge L1_k_done

    /* A[i*nk+k] = A[rdi + k] */
    movq %rdi, %rax
    addq %rdx, %rax
    movsd (%r9,%rax,8), %xmm1

    /* B[k*nj+j] = B[rdx*nj + rcx] */
    movq %rdx, %rax
    imulq %r13, %rax        /* k*nj */
    addq %rcx, %rax
    movsd (%r10,%rax,8), %xmm2

    mulsd %xmm1, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp L1_k

L1_k_done:
    /* Store tmp[tmp_index] */
    movq %rsi, %rax
    movsd %xmm0, (%r8,%rax,8)

    incq %rcx
    jmp L1_j

L1_j_done:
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
    movq %rax, %rsi         /* D_row_offset */

    /* tmp row offset = i*nj */
    movq %rbp, %rax
    imulq %r13, %rax        /* i*nj */
    movq %rax, %rdi         /* tmp_row_offset */

    /* j loop */
    xorl %ecx, %ecx         /* j = 0 */
L2_j:
    cmpq %r15, %rcx
    jge L2_j_done

    /* D index = D_row_offset + j */
    movq %rsi, %rax
    addq %rcx, %rax
    movq %rax, %rsi         /* D_index */

    /* Start with beta*D[i][j] */
    movsd (%rbx,%rax,8), %xmm0
    mulsd %xmm7, %xmm0

    /* k loop over nj */
    xorl %edx, %edx         /* k = 0 */
L2_k:
    cmpq %r13, %rdx
    jge L2_k_done

    /* tmp[i*nj+k] = tmp[rdi + rdx] */
    movq %rdi, %rax
    addq %rdx, %rax
    movsd (%r8,%rax,8), %xmm1

    /* C[k*nl+j] = C[rdx*nl + rcx] */
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movsd (%r11,%rax,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp L2_k

L2_k_done:
    /* Store D[D_index] */
    movq %rsi, %rax
    movsd %xmm0, (%rbx,%rax,8)

    incq %rcx
    jmp L2_j

L2_j_done:
    incq %rbp
    jmp L2_outer

L2_done:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
