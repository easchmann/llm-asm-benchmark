.globl gemm

gemm:
    /* 
     * Arguments (System V AMD64 ABI):
     * rdi = ni
     * rsi = nj
     * rdx = nk
     * xmm0 = alpha (double)
     * xmm1 = beta (double)
     * rcx = C
     * r8 = A
     * r9 = B
     */
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    /* Save parameters */
    mov r12, rdi            /* r12 = ni */
    mov r13, rsi            /* r13 = nj */
    mov r14, rdx            /* r14 = nk */
    movsd [rsp], xmm0       /* save alpha on stack */
    mov r15, xmm1           /* r15 = beta (as bits) */
    mov rbx, rcx            /* rbx = C */
    
    /* Precompute nj*8 (stride in bytes for row of C and B) */
    mov rax, r13
    shl rax, 3              /* rax = nj * 8 */
    
    /* Loop over rows of C (i from 0 to ni-1) */
    xor r10, r10            /* r10 = i */
    
.L_i_loop:
    cmp r10, r12
    jge .L_i_end
    
    /* Loop over columns of C (j from 0 to nj-1) */
    xor r11, r11            /* r11 = j */
    
.L_j_loop:
    cmp r11, r13
    jge .L_j_end
    
    /* Compute C[i,j] = alpha * A[i,:] · B[:,j] + beta * C[i,j] */
    
    /* Initialize accumulator to 0 */
    xorpd xmm2, xmm2
    
    /* Inner product: A[i,k] * B[k,j] for k = 0..nk-1 */
    xor rcx, rcx            /* rcx = k */
    
.L_k_loop:
    cmp rcx, r14
    jge .L_k_end
    
    /* Compute offset: A[i*nk + k] */
    mov rax, r10
    imul rax, r14           /* rax = i * nk */
    add rax, rcx            /* rax = i * nk + k */
    shl rax, 3              /* rax = (i*nk + k) * 8 */
    movsd xmm3, [r8 + rax]  /* xmm3 = A[i,k] */
    
    /* Compute offset: B[k*nj + j] */
    mov rax, rcx
    imul rax, r13           /* rax = k * nj */
    add rax, r11            /* rax = k * nj + j */
    shl rax, 3              /* rax = (k*nj + j) * 8 */
    movsd xmm4, [r9 + rax]  /* xmm4 = B[k,j] */
    
    /* Multiply and accumulate */
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc rcx
    jmp .L_k_loop
    
.L_k_end:
    /* Now xmm2 = A[i,:] · B[:,j] */
    
    /* Multiply by alpha */
    movsd xmm0, [rsp]       /* xmm0 = alpha */
    mulsd xmm2, xmm0
    
    /* Load C[i,j] and multiply by beta */
    mov rax, r10
    imul rax, r13           /* rax = i * nj */
    add rax, r11            /* rax = i * nj + j */
    shl rax, 3              /* rax = (i*nj + j) * 8 */
    movsd xmm3, [rbx + rax] /* xmm3 = C[i,j] */
    
    movsd xmm1, r15         /* xmm1 = beta */
    mulsd xmm3, xmm1
    
    /* Add and store */
    addsd xmm2, xmm3
    movsd [rbx + rax], xmm2
    
    inc r11
    jmp .L_j_loop
    
.L_j_end:
    inc r10
    jmp .L_i_loop
    
.L_i_end:
    /* Restore registers and return */
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
