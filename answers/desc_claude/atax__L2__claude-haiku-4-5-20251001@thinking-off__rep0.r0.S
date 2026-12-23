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
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        /* r12 = m */
    mov r13, rsi        /* r13 = n */
    mov r14, rdx        /* r14 = A */
    mov r15, rcx        /* r15 = x */
    /* r8 = y (already set) */
    /* r9 = tmp (already set) */
    
    /* Step 1: Compute tmp = A * x
     * tmp is length m, x is length n, A is m x n
     * tmp[i] = sum(A[i*n + j] * x[j]) for j in [0, n)
     */
    
    xor rbx, rbx        /* rbx = i (row counter) */
    
.L_tmp_loop:
    cmp rbx, r12
    jge .L_tmp_done
    
    /* Compute tmp[i] = A[i*n + j] . x for all j */
    xorpd xmm0, xmm0   /* accumulator = 0.0 */
    xor rax, rax        /* rax = j (column counter) */
    
.L_tmp_inner:
    cmp rax, r13
    jge .L_tmp_inner_done
    
    /* Load A[i*n + j] */
    mov r10, rbx
    imul r10, r13       /* r10 = i * n */
    add r10, rax        /* r10 = i * n + j */
    movsd xmm1, [r14 + r10*8]  /* xmm1 = A[i*n + j] */
    
    /* Load x[j] */
    movsd xmm2, [r15 + rax*8]   /* xmm2 = x[j] */
    
    /* Multiply and accumulate */
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_tmp_inner
    
.L_tmp_inner_done:
    /* Store tmp[i] */
    movsd [r9 + rbx*8], xmm0
    
    inc rbx
    jmp .L_tmp_loop
    
.L_tmp_done:
    /* Step 2: Compute y = A^T * tmp
     * y is length n, tmp is length m, A is m x n
     * y[j] = sum(A[i*n + j] * tmp[i]) for i in [0, m)
     */
    
    xor rbx, rbx        /* rbx = j (column counter) */
    
.L_y_loop:
    cmp rbx, r13
    jge .L_y_done
    
    /* Compute y[j] = A^T[j,:] . tmp */
    xorpd xmm0, xmm0   /* accumulator = 0.0 */
    xor rax, rax        /* rax = i (row counter) */
    
.L_y_inner:
    cmp rax, r12
    jge .L_y_inner_done
    
    /* Load A[i*n + j] */
    mov r10, rax
    imul r10, r13       /* r10 = i * n */
    add r10, rbx        /* r10 = i * n + j */
    movsd xmm1, [r14 + r10*8]   /* xmm1 = A[i*n + j] */
    
    /* Load tmp[i] */
    movsd xmm2, [r9 + rax*8]     /* xmm2 = tmp[i] */
    
    /* Multiply and accumulate */
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_y_inner
    
.L_y_inner_done:
    /* Store y[j] */
    movsd [r8 + rbx*8], xmm0
    
    inc rbx
    jmp .L_y_loop
    
.L_y_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
