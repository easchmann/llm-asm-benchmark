/* mm2.S - implementation of mm2 function */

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
    /* 8(%rsp)  -> alpha (double) 
       16(%rsp) -> beta  (double)
       24(%rsp) -> tmp
       32(%rsp) -> A
       40(%rsp) -> B
       48(%rsp) -> C
       56(%rsp) -> D   */

    movsd 8(%rsp), %xmm6    /* alpha */
    movsd 16(%rsp), %xmm7   /* beta */

    movq 24(%rsp), %r13     /* tmp */
    movq 32(%rsp), %r14     /* A */
    movq 40(%rsp), %r15     /* B */
    movq 48(%rsp), %r9      /* C */
    movq 56(%rsp), %r8      /* D */

    /* ---- First loop: tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j] ---- */
    movq %r10, %rax         /* i = 0 */
    xorl %ebp, %ebp         /* i = 0 */
L1_outer:
    cmpq %r10, %rbp
    jge L1_done

    /* tmp row offset for i */
    movq %rbp, %rdx
    imulq %r11, %rdx        /* i*nj */
    /* A row offset */
    movq %rbp, %rcx
    imulq %rbx, %rcx        /* i*nk */

    /* j = 0 */
    xorl %esi, %esi
L1_inner_j:
    cmpq %r11, %rsi
    jge L1_inner_j_done

    /* tmp index = i*nj + j */
    movq %rdx, %rdi
    addq %rsi, %rdi         /* tmp_idx */

    /* init zero */
    xorpd %xmm0, %xmm0
    movq %rdi, %rax         /* for later storing */
    leaq (%r13,%rdi,8), %r8 /* tmp_ptr = tmp + idx*8 */
    movsd %xmm0, (%r8)      /* tmp[i][j] = 0 */

    /* k loop */
    movq %r15, %r8          /* B base */
    movq %r14, %r9          /* A base */
    movq %rbx, %rcx         /* k counter */
    xorl %edi, %edi         /* k = 0 */
L1_k:
    cmpq %rbx, %rdi
    jge L1_k_done

    /* A[i*nk+k] */
    movq %rcx, %rax
    addq %rdi, %rax         /* i*nk + k */
    leaq (%r9,%rax,8), %rax
    movsd (%rax), %xmm1     /* A val */

    /* B[k*nj+j] */
    movq %rdi, %rax
    imulq %r11, %rax        /* k*nj */
    addq %rsi, %rax         /* + j */
    leaq (%r8,%rax,8), %rax
    movsd (%rax), %xmm2     /* B val */

    /* tmp += alpha * A * B */
    mulsd %xmm1, %xmm2
    mulsd %xmm6, %xmm2      /* alpha * A*B */
    addsd (%r13,%rsi,8), %xmm2  /* Add to current tmp in memory (for scalar) */
    /* Actually need to accumulate in register because we read/write */
    movsd (%r13,%rdi,8), %xmm3
    /* Wait, easier: load existing tmp value from memory, add, store */
    movsd (%r13,%rdi,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%rdi,8)

    incq %rdi
    jmp L1_k

L1_k_done:
    incq %rsi
    jmp L1_inner_j

L1_inner_j_done:
    incq %rbp
    jmp L1_outer

L1_done:

    /* ---- Second loop: D[i*nl+j] *= beta; plus tmp * C ---- */
    movq %r10, %rbp         /* i = 0 */
L2_outer:
    cmpq %r10, %rbp
    jge L2_done

    movq %rbp, %rax
    imulq %r12, %rax        /* i*nl (D row) */
    movq %rbp, %rdx
    imulq %r11, %rdx        /* i*nj (tmp row) */

    xorl %esi, %esi         /* j = 0 */
L2_inner_j:
    cmpq %r12, %rsi
    jge L2_inner_j_done

    /* D index = i*nl + j */
    movq %rax, %rdi
    addq %rsi, %rdi
    leaq (%r8,%rdi,8), %rdi /* D_ptr */

    /* D[i][j] *= beta */
    movsd (%rdi), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi)

    /* sum over k (0..nj-1) */
    movq %r15, %r9          /* C(base) */
    movq %r13, %r10         /* tmp base */
    movq %r11, %rcx         /* nj */
    xorl %edi, %edi         /* k */
L2_k:
    cmpq %r11, %rdi
    jge L2_k_done

    /* tmp[i][k] */
    movq %rdx, %rbx
    addq %rdi, %rbx
    movq (%r10,%rbx,8), %xmm1   /* tmp value */

    /* C[k*nl + j] */
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    movq (%r9,%rax,8), %xmm2    /* C value */

    mulsd %xmm1, %xmm2
    movsd (%rdi), %xmm0         /* reload D current */
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rdi)

    incq %rdi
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
