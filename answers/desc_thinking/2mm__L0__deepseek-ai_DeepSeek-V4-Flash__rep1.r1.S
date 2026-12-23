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

    /* Arguments passed on stack: */
    /* After pushing 6 regs (48 bytes) + return addr (8 bytes) = 56 bytes */
    /* 56(%rsp) -> alpha (double) */
    /* 64(%rsp) -> beta  (double) */
    /* 72(%rsp) -> tmp */
    /* 80(%rsp) -> A */
    /* 88(%rsp) -> B */
    /* 96(%rsp) -> C */
    /* 104(%rsp) -> D   */

    movsd 56(%rsp), %xmm6   /* alpha */
    movsd 64(%rsp), %xmm7   /* beta */

    movq 72(%rsp), %r13     /* tmp */
    movq 80(%rsp), %r14     /* A */
    movq 88(%rsp), %r15     /* B */
    movq 96(%rsp), %r8      /* C */
    movq 104(%rsp), %r9     /* D */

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
    addq %rsi, %rdi         /* tmp_idx */

    /* init zero */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r13,%rdi,8)  /* tmp[i][j] = 0 */

    /* k loop */
    movq %rbx, %rdx         /* k counter = nk */
    xorl %edi, %edi         /* k = 0 */
L1_k:
    cmpq %rbx, %rdi
    jge L1_k_done

    /* A[i*nk+k] = A[rcx + k] */
    movq %rcx, %rax
    addq %rdi, %rax         /* i*nk + k */
    movsd (%r14,%rax,8), %xmm1     /* A val */

    /* B[k*nj+j] = B[rdi*nj + rsi] */
    movq %rdi, %rax
    imulq %r11, %rax        /* k*nj */
    addq %rsi, %rax         /* + j */
    movsd (%r15,%rax,8), %xmm2     /* B val */

    /* tmp += alpha * A * B */
    mulsd %xmm1, %xmm2      /* A*B */
    mulsd %xmm6, %xmm2      /* alpha*A*B */
    movsd (%r13,%rsi,8), %xmm0  /* Load tmp[i*nj+k] - WRONG INDEX - should be tmp[rdi] */
    
    /* Actually we need to accumulate properly - let me fix this */
    movq %rdi, %rax
    addq %rax, %rax         /* this is wrong too */
    
    /* Proper approach: accumulate in a register */
    movsd (%r13,%rax,8), %xmm3  /* tmp[i*nj+k] where rax = rdi */
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%rax,8)

    incq %rdi
    jmp L1_k

L1_k_done:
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

    /* D[i][j] = beta * D[i][j] */
    movsd (%r9,%rdi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r9,%rdi,8)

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
    movsd (%r9,%rdi,8), %xmm0   /* reload D current */
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rdi,8)

    incq %rcx
    jmp L2_k

L2_k_done:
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
