.globl trmm

trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        /* r12 = m */
    movq %rsi, %r13        /* r13 = n */
    movapd %xmm0, %xmm15   /* xmm15 = alpha */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* B = alpha * A^T * B
     * For each element B[i,j]:
     *   B[i,j] = alpha * (A[i,i] * B[i,j] + sum_{k>i} A[k,i] * B[k,j])
     *          = alpha * (B[i,j] + sum_{k>i} A[k,i] * B[k,j])
     */
    
    testq %r13, %r13       /* if n <= 0, skip */
    jle .Ldone
    
    testq %r12, %r12       /* if m <= 0, skip */
    jle .Ldone
    
    xorq %r10, %r10        /* r10 = j (column counter) */
    
.Lcol_loop:
    cmp %r13, %r10
    jge .Ldone
    
    /* Process column j */
    /* Process rows from bottom to top (i = m-1, m-2, ..., 0) */
    movq %r12, %r8         /* r8 = i counter */
    
.Lrow_loop:
    decq %r8               /* i-- */
    js .Lcol_loop_next     /* if i < 0, go to next column */
    
    /* Compute B[i, j] = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j]) */
    
    /* B[i,j] is at index i*n + j */
    movq %r8, %rax        /* rax = i */
    imulq %r13, %rax      /* rax = i * n */
    addq %r10, %rax       /* rax = i * n + j */
    
    movsd (%r15, %rax, 8), %xmm1  /* xmm1 = B[i,j] */
    mulsd %xmm15, %xmm1           /* xmm1 = alpha * B[i,j] */
    
    /* Compute sum of A[k,i] * B[k,j] for k = i+1 to m-1 */
    pxor %xmm2, %xmm2     /* xmm2 = 0 (accumulator for sum) */
    
    movq %r8, %r9          /* r9 = k = i + 1 */
    incq %r9
    
.Linner_loop:
    cmp %r12, %r9
    jge .Linner_done
    
    /* A[k,i] is at index k*m + i in row-major layout */
    movq %r9, %rbx        /* rbx = k */
    imulq %r12, %rbx      /* rbx = k * m */
    addq %r8, %rbx        /* rbx = k * m + i (offset to A[k,i]) */
    
    /* B[k,j] is at index k*n + j */
    movq %r9, %rax        /* rax = k */
    imulq %r13, %rax      /* rax = k * n */
    addq %r10, %rax       /* rax = k * n + j (offset to B[k,j]) */
    
    movsd (%r14, %rbx, 8), %xmm3  /* xmm3 = A[k,i] */
    movsd (%r15, %rax, 8), %xmm4  /* xmm4 = B[k,j] */
    mulsd %xmm3, %xmm4           /* xmm4 = A[k,i] * B[k,j] */
    addsd %xmm4, %xmm2           /* xmm2 += A[k,i] * B[k,j] */
    
    incq %r9
    jmp .Linner_loop
    
.Linner_done:
    /* xmm2 contains sum of A[k,i] * B[k,j] for k > i */
    mulsd %xmm15, %xmm2           /* xmm2 = alpha * sum */
    addsd %xmm2, %xmm1           /* xmm1 = alpha*B[i,j] + alpha*sum */
    
    /* Store result back to B[i,j] */
    /* B[i,j] is at index i*n + j */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    jmp .Lrow_loop
    
.Lcol_loop_next:
    incq %r10
    jmp .Lcol_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
