.section .text
.globl gemm
.type gemm, @function

gemm:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp            /* Allocate space for locals and alignment */
    
    /* Arguments (System V AMD64 ABI):
     * rdi = ni
     * rsi = nj
     * rdx = nk
     * xmm0 = alpha (double)
     * xmm1 = beta (double)
     * rcx = C
     * r8 = A
     * r9 = B
     */
    
    movsd %xmm0, -8(%rbp)    /* Save alpha */
    movsd %xmm1, -16(%rbp)   /* Save beta */
    
    /* rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B */
    
    xor %rax, %rax           /* rax = i = 0 */
    
.L_i_loop:
    cmp %rdi, %rax
    jge .L_i_done
    
    /* Multiply C row by beta: C[i*nj + j] *= beta */
    xor %r10, %r10          /* r10 = j = 0 */
    
.L_beta_loop:
    cmp %rsi, %r10
    jge .L_beta_done
    
    /* Remaining elements */
    mov %rsi, %r11
    sub %r10, %r11
    cmp $2, %r11
    jl .L_beta_single
    
    /* Load 2 doubles from C[i*nj + j] and multiply by beta */
    mov %rax, %r11
    imul %rsi, %r11
    add %r10, %r11
    movsd -16(%rbp), %xmm0  /* Load beta */
    unpcklpd %xmm0, %xmm0   /* Broadcast to xmm0 */
    movupd (%rcx,%r11,8), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rcx,%r11,8)
    
    add $2, %r10
    jmp .L_beta_loop
    
.L_beta_single:
    cmp %rsi, %r10
    jge .L_beta_done
    
    mov %rax, %r11
    imul %rsi, %r11
    add %r10, %r11
    movsd -16(%rbp), %xmm0  /* Load beta */
    movsd (%rcx,%r11,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%r11,8)
    
    inc %r10
    jmp .L_beta_loop
    
.L_beta_done:
    /* Inner k-j loops */
    xor %r11, %r11          /* r11 = k = 0 */
    
.L_k_loop:
    cmp %rdx, %r11
    jge .L_k_done
    
    /* Load A[i*nk + k] */
    mov %rax, %r10
    imul %rdx, %r10
    add %r11, %r10
    movsd (%r8,%r10,8), %xmm0  /* xmm0 = A[i*nk + k] */
    
    /* Multiply by alpha */
    movsd -8(%rbp), %xmm1   /* Load alpha */
    mulsd %xmm1, %xmm0      /* xmm0 = alpha * A[i*nk + k] */
    
    /* Broadcast to xmm1 for paired operations */
    movsd %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1   /* xmm1 = [alpha*A[i*nk+k], alpha*A[i*nk+k]] */
    
    xor %r10, %r10          /* r10 = j = 0 */
    
.L_j_loop:
    cmp %rsi, %r10
    jge .L_j_done
    
    /* Process up to 2 elements at a time */
    mov %rsi, %r13
    sub %r10, %r13
    cmp $2, %r13
    jl .L_j_single
    
    /* C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] (2 elements) */
    mov %r11, %r13
    imul %rsi, %r13
    add %r10, %r13
    movupd (%r9,%r13,8), %xmm2  /* Load B[k*nj + j:j+1] */
    
    mulpd %xmm1, %xmm2      /* Multiply by alpha*A[i*nk+k] */
    
    mov %rax, %r13
    imul %rsi, %r13
    add %r10, %r13
    movupd (%rcx,%r13,8), %xmm3
    addpd %xmm2, %xmm3
    movupd %xmm3, (%rcx,%r13,8)
    
    add $2, %r10
    jmp .L_j_loop
    
.L_j_single:
    cmp %rsi, %r10
    jge .L_j_done
    
    /* C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j] (1 element) */
    mov %r11, %r13
    imul %rsi, %r13
    add %r10, %r13
    movsd (%r9,%r13,8), %xmm2
    
    mulsd %xmm0, %xmm2
    
    mov %rax, %r13
    imul %rsi, %r13
    add %r10, %r13
    movsd (%rcx,%r13,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx,%r13,8)
    
    inc %r10
    jmp .L_j_loop
    
.L_j_done:
    inc %r11
    jmp .L_k_loop
    
.L_k_done:
    inc %rax
    jmp .L_i_loop
    
.L_i_done:
    mov %rbp, %rsp
    pop %rbp
    ret
