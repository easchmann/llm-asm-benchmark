.globl bicg

/*
 * bicg: compute s = A^T * r and q = A * p
 * 
 * Arguments (System V x86-64 calling convention):
 * rdi = m (number of columns)
 * rsi = n (number of rows)
 * rdx = A (pointer to matrix, n x m, row-major)
 * rcx = s (pointer to output vector, m elements)
 * r8  = q (pointer to output vector, n elements)
 * r9  = p (pointer to input vector, m elements)
 * [rsp+8] = r (pointer to input vector, n elements)
 */

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Read the 7th argument before it gets too far */
    mov 16(%rbp), %r11    /* r11 = r */
    
    /* Save arguments */
    mov %rdi, %r12        /* r12 = m */
    mov %rsi, %r13        /* r13 = n */
    mov %rdx, %r14        /* r14 = A */
    mov %rcx, %r15        /* r15 = s */
    mov %r8, %rbx         /* rbx = q */
    mov %r9, %r10         /* r10 = p */
    
    /* Initialize s to zero (m elements) */
    xorpd %xmm0, %xmm0    /* xmm0 = 0.0 */
    xor %r8, %r8
    cmp %r12, %r8
    jge init_s_done
init_s_loop:
    movsd %xmm0, (%r15, %r8, 8)
    add $1, %r8
    cmp %r12, %r8
    jl init_s_loop
init_s_done:
    
    /* Initialize q to zero (n elements) */
    xorpd %xmm0, %xmm0    /* xmm0 = 0.0 */
    xor %r8, %r8
    cmp %r13, %r8
    jge init_q_done
init_q_loop:
    movsd %xmm0, (%rbx, %r8, 8)
    add $1, %r8
    cmp %r13, %r8
    jl init_q_loop
init_q_done:
    
    /* Main loop: for each row i from 0 to n-1 */
    xor %r8, %r8          /* r8 = i (row index) */
row_loop:
    cmp %r13, %r8
    jge row_loop_done
    
    /* Load r[i] */
    movsd (%r11, %r8, 8), %xmm0  /* xmm0 = r[i] */
    
    /* Load q[i] base value (should be 0 from init) */
    movsd (%rbx, %r8, 8), %xmm1  /* xmm1 = q[i] accumulator */
    
    /* Inner loop: for each column j from 0 to m-1 */
    xor %r9, %r9          /* r9 = j (column index) */
col_loop:
    cmp %r12, %r9
    jge col_loop_done
    
    /* Get A[i*m + j] */
    mov %r8, %rax
    imul %r12, %rax       /* rax = i*m */
    add %r9, %rax         /* rax = i*m + j */
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = A[i*m + j] */
    
    /* s[j] += A[i*m + j] * r[i] */
    movsd (%r15, %r9, 8), %xmm3  /* xmm3 = s[j] */
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4    /* xmm4 = A[i*m + j] * r[i] */
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r15, %r9, 8)
    
    /* q[i] += A[i*m + j] * p[j] */
    movsd (%r10, %r9, 8), %xmm5   /* xmm5 = p[j] */
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6    /* xmm6 = A[i*m + j] * p[j] */
    addsd %xmm6, %xmm1    /* xmm1 = q[i] accumulator */
    
    add $1, %r9
    jmp col_loop
    
col_loop_done:
    /* Store accumulated q[i] */
    movsd %xmm1, (%rbx, %r8, 8)
    
    add $1, %r8
    jmp row_loop
    
row_loop_done:
    
    /* Restore registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
