.globl trmm

/*
 * Function: trmm
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Computes: B = alpha * A^T * B
 * where A is m x m unit lower triangular (ones on diagonal, only strictly lower part stored)
 * and B is m x n matrix (overwritten with result)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = m (number of rows)
 *   rsi = n (number of columns)
 *   xmm0 = alpha (double)
 *   rdx = A pointer
 *   rcx = B pointer
 */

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
     * We process column by column of the result.
     * For each column j of B, we compute:
     *   B[i,j] = alpha * (A^T[i,:] . B[:,j])
     *            = alpha * (A[:,i] . B[:,j])
     * Since A is unit lower triangular, A[k,i] = 0 for k < i, and A[i,i] = 1
     * So: B[i,j] = alpha * (A[i,i] * B[i,j] + sum_{k>i} A[k,i] * B[k,j])
     *             = alpha * (B[i,j] + sum_{k>i} A[k,i] * B[k,j])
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
    movq %r10, %r11        /* r11 = j */
    imulq %r12, %r11       /* r11 = j * m (offset to start of column j in B) */
    
    /* Process rows from bottom to top (i = m-1, m-2, ..., 0) */
    movq %r12, %r8         /* r8 = i counter */
    
.Lrow_loop:
    decq %r8               /* i-- */
    js .Lcol_loop_next     /* if i < 0, go to next column */
    
    /* Compute B[i, j] = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j]) */
    
    movsd (%r15, %r11, 8), %xmm1  /* xmm1 = B[i,j] */
    mulsd %xmm15, %xmm1           /* xmm1 = alpha * B[i,j] */
    
    /* Add contributions from k > i */
    movq %r8, %r9          /* r9 = i */
    incq %r9               /* r9 = i + 1 */
    
    /* Compute sum of A[k,i] * B[k,j] for k = i+1 to m-1 */
    pxor %xmm2, %xmm2     /* xmm2 = 0 (accumulator for sum) */
    
.Linner_loop:
    cmp %r12, %r9
    jge .Linner_done
    
    /* A[k,i] is at index k*m + i in row-major layout */
    movq %r9, %rax        /* rax = k */
    imulq %r12, %rax      /* rax = k * m */
    addq %r8, %rax        /* rax = k * m + i (offset to A[k,i]) */
    
    /* B[k,j] is at index k*n + j */
    movq %r9, %rbx        /* rbx = k */
    imulq %r13, %rbx      /* rbx = k * n */
    addq %r10, %rbx       /* rbx = k * n + j (offset to B[k,j]) */
    
    movsd (%r14, %rax, 8), %xmm3  /* xmm3 = A[k,i] */
    movsd (%r15, %rbx, 8), %xmm4  /* xmm4 = B[k,j] */
    mulsd %xmm3, %xmm4           /* xmm4 = A[k,i] * B[k,j] */
    addsd %xmm4, %xmm2           /* xmm2 += A[k,i] * B[k,j] */
    
    incq %r9
    jmp .Linner_loop
    
.Linner_done:
    /* xmm2 contains sum of A[k,i] * B[k,j] for k > i */
    mulsd %xmm15, %xmm2           /* xmm2 = alpha * sum */
    addsd %xmm2, %xmm1           /* xmm1 = alpha*B[i,j] + alpha*sum */
    
    /* Store result back to B[i,j] */
    movsd %xmm1, (%r15, %r11, 8)
    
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
