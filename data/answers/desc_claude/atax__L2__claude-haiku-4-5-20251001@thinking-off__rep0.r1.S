.globl atax

atax:
    /* Arguments (System V x86-64 calling convention):
     * rdi = m (number of rows in A)
     * rsi = n (number of columns in A)
     * rdx = A (pointer to m x n matrix, row-major)
     * rcx = x (pointer to vector of length n)
     * r8 = y (pointer to vector of length n, output)
     * r9 = tmp (pointer to vector of length m, scratch space)
     */
    
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    movq rdi, r12       /* r12 = m */
    movq rsi, r13       /* r13 = n */
    movq rdx, r14       /* r14 = A */
    movq rcx, r15       /* r15 = x */
    /* r8 = y (already set) */
    /* r9 = tmp (already set) */
    
    /* Step 1: Compute tmp = A * x
     * tmp is length m, x is length n, A is m x n
     * tmp[i] = sum(A[i*n + j] * x[j]) for j in [0, n)
     */
    
    xorq rbx, rbx       /* rbx = i (row counter) */
    
.L_tmp_loop:
    cmpq rbx, r12
    jge .L_tmp_done
    
    /* Compute tmp[i] = A[i*n + j] . x for all j */
    xorpd xmm0, xmm0   /* accumulator = 0.0 */
    xorq rax, rax       /* rax = j (column counter) */
    
.L_tmp_inner:
    cmpq rax, r13
    jge .L_tmp_inner_done
    
    /* Load A[i*n + j] */
    movq rbx, r10
    imulq r13, r10      /* r10 = i * n */
    addq rax, r10       /* r10 = i * n + j */
    movsd [r14 + r10*8], xmm1  /* xmm1 = A[i*n + j] */
    
    /* Load x[j] */
    movsd [r15 + rax*8], xmm2  /* xmm2 = x[j] */
    
    /* Multiply and accumulate */
    mulsd xmm2, xmm1
    addsd xmm1, xmm0
    movapd xmm0, xmm1
    
    incq rax
    jmp .L_tmp_inner
    
.L_tmp_inner_done:
    /* Store tmp[i] */
    movsd xmm0, [r9 + rbx*8]
    
    incq rbx
    jmp .L_tmp_loop
    
.L_tmp_done:
    /* Step 2: Compute y = A^T * tmp
     * y is length n, tmp is length m, A is m x n
     * y[j] = sum(A[i*n + j] * tmp[i]) for i in [0, m)
     */
    
    xorq rbx, rbx       /* rbx = j (column counter) */
    
.L_y_loop:
    cmpq rbx, r13
    jge .L_y_done
    
    /* Compute y[j] = A^T[j,:] . tmp */
    xorpd xmm0, xmm0   /* accumulator = 0.0 */
    xorq rax, rax       /* rax = i (row counter) */
    
.L_y_inner:
    cmpq rax, r12
    jge .L_y_inner_done
    
    /* Load A[i*n + j] */
    movq rax, r10
    imulq r13, r10      /* r10 = i * n */
    addq rbx, r10       /* r10 = i * n + j */
    movsd [r14 + r10*8], xmm1  /* xmm1 = A[i*n + j] */
    
    /* Load tmp[i] */
    movsd [r9 + rax*8], xmm2   /* xmm2 = tmp[i] */
    
    /* Multiply and accumulate */
    mulsd xmm2, xmm1
    addsd xmm1, xmm0
    movapd xmm0, xmm1
    
    incq rax
    jmp .L_y_inner
    
.L_y_inner_done:
    /* Store y[j] */
    movsd xmm0, [r8 + rbx*8]
    
    incq rbx
    jmp .L_y_loop
    
.L_y_done:
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    ret
