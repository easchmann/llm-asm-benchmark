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

    /* Load arguments */
    movq %rdi, %r10         /* ni */
    movq %rsi, %r11         /* nj */
    movq %rdx, %rbx         /* nk */
    movq %rcx, %r12         /* nl */

    /* Stack layout after 6 pushes + sub:
       0(%rsp)   - alignment
       8(%rsp)   - r15
       16(%rsp)  - r14
       24(%rsp)  - r13
       32(%rsp)  - r12
       40(%rsp)  - rbx
       48(%rsp)  - rbp
       56(%rsp)  - return addr
       64(%rsp)  - alpha (double)
       72(%rsp)  - beta  (double)
       80(%rsp)  - tmp
       88(%rsp)  - A
       96(%rsp)  - B
       104(%rsp) - C
       112(%rsp) - D
    */

    movsd 64(%rsp), %xmm6   /* alpha */
    movsd 72(%rsp), %xmm7   /* beta */

    movq 80(%rsp), %r13     /* tmp */
    movq 88(%rsp), %r14     /* A */
    movq 96(%rsp), %r15     /* B */
    movq 104(%rsp), %r8     /* C */
    movq 112(%rsp), %r9     /* D */

    /* ---- First loop: tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j] ---- */
    xorl %ebp, %ebp         /* i = 0 */
L1_outer:
    cmpq %r10, %rbp
    jge L1_done

    /* tmp row offset for i */
    movq %rbp, %rax
    imulq %r11, %rax        /* i*nj */
    /* A row offset */
    movq %rbp, %rcx
    imulq %rbx, %rcx        /* i*nk */

    /* j = 0 */
    xorl %esi, %esi
L1_inner_j:
    cmpq %r11, %rsi
    jge L1_inner_j_done

    /* tmp index = i*nj + j */
    movq %rax, %rdi
    addq %rsi, %rdi

    /* init zero and accumulate */
    xorpd %xmm0, %xmm0

    /* k loop */
    xorl %edi, %edi         /* k = 0 */
L1_k:
    cmpq %rbx, %rdi
    jge L1_k_done

    /* A[i*nk+k] = A[rcx + k] */
    movq %rcx, %rax
    addq %rdi, %rax
    movsd (%r14,%rax,8), %xmm1     /* A val */

    /* B[k*nj+j] = B[rdi*nj + rsi] */
    movq %rdi, %rax
    imulq %r11, %rax        /* k*nj */
    addq %rsi, %rax
    movsd (%r15,%rax,8), %xmm2     /* B val */

    /* tmp += alpha * A * B */
    mulsd %xmm1, %xmm2      /* A*B */
    mulsd %xmm6, %xmm2      /* alpha*A*B */
    addsd %xmm2, %xmm0      /* accumulate */

    incq %rdi
    jmp L1_k

L1_k_done:
    /* Store tmp[i*nj+j] */
    movq %rax, %rdi
    addq %rsi, %rdi         /* i*nj + j */
    movsd %xmm0, (%r13,%rdi,8)

    incq %rsi
    jmp L1_inner_j

L1_inner_j_done:
    incq %rbp
    jmp L1_outer

L1_done:

    /* ---- Second loop: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j] ---- */
    xorl %ebp, %ebp         /* i = 0 */
L2_outer:
    cmpq %r10, %rbp
    jge L2_done

    /* D row offset = i*nl */
    movq %rbp, %rax
    imulq %r12, %rax        /* i*nl */
    /* tmp row offset = i*nj */
    movq %rbp, %rdx
    imulq %r11, %rdx        /* i*nj */

    xorl %esi, %esi         /* j = 0 */
L2_inner_j:
    cmpq %r12, %rsi
    jge L2_inner_j_done

    /* D index = i*nl + j */
    movq %rax, %rdi
    addq %rsi, %rdi

    /* Start with beta*D[i][j] */
    movsd (%r9,%rdi,8), %xmm0
    mulsd %xmm7, %xmm0

    /* sum over k (0..nj-1) */
    xorl %ecx, %ecx         /* k = 0 */
L2_k:
    cmpq %r11, %rcx
    jge L2_k_done

    /* tmp[i*nj+k] = tmp[rdx + rcx] */
    movq %rdx, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm1   /* tmp val */

    /* C[k*nl + j] = C[rcx*nl + rsi] */
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    movsd (%r8,%rax,8), %xmm2    /* C val */

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rcx
    jmp L2_k

L2_k_done:
    /* Store back to D */
    movq %rax, %rdi
    addq %rsi, %rdi         /* i*nl + j */
    movsd %xmm0, (%r9,%rdi,8)

    incq %rsi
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
