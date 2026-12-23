.globl gemm

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
 * 
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * xmm0 = alpha
 * xmm1 = beta
 * rcx = C
 * r8 = A
 * r9 = B
 */

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            /* Space for alpha and beta on stack */
    
    mov %rdi, %r12          /* ni */
    mov %rsi, %r13          /* nj */
    mov %rdx, %r14          /* nk */
    mov %rcx, %r15          /* C pointer */
    
    /* Save A and B pointers in callee-saved registers */
    mov %r8, %rbx           /* A pointer */
    /* B pointer is in r9, we'll use it directly */
    
    /* Save alpha and beta on stack */
    movsd %xmm0, -48(%rbp)  /* alpha */
    movsd %xmm1, -56(%rbp)  /* beta */
    
    xor %r11, %r11          /* i = 0 */
    
.L_i_loop:
    cmp %r11, %r12
    jge .L_end
    
    xor %rcx, %rcx          /* j = 0 */
    
.L_j_loop:
    cmp %rcx, %r13
    jge .L_i_next
    
    /* Compute offset: i*nj + j */
    mov %r11, %rax
    imul %r13, %rax         /* i * nj */
    add %rcx, %rax          /* i * nj + j */
    
    /* Load C[i*nj + j] and multiply by beta */
    movsd (%r15,%rax,8), %xmm2
    movsd -56(%rbp), %xmm3  /* beta */
    mulsd %xmm3, %xmm2
    
    /* Initialize dot product accumulator */
    xorpd %xmm4, %xmm4
    xor %r8, %r8            /* k = 0 */
    
.L_k_loop:
    cmp %r8, %r14
    jge .L_k_done
    
    /* Compute A[i*nk + k] offset */
    mov %r11, %rax
    imul %r14, %rax         /* i * nk */
    add %r8, %rax           /* i * nk + k */
    
    /* Load A[i*nk + k] */
    movsd (%rbx,%rax,8), %xmm5
    
    /* Compute B[k*nj + j] offset */
    mov %r8, %rax
    imul %r13, %rax         /* k * nj */
    add %rcx, %rax          /* k * nj + j */
    
    /* Load B[k*nj + j] */
    movsd (%r9,%rax,8), %xmm6
    
    /* Multiply and accumulate */
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r8
    jmp .L_k_loop
    
.L_k_done:
    /* Multiply dot product by alpha */
    movsd -48(%rbp), %xmm5  /* alpha */
    mulsd %xmm5, %xmm4
    
    /* Add beta*C */
    addsd %xmm2, %xmm4
    
    /* Store result */
    mov %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd %xmm4, (%r15,%rax,8)
    
    inc %rcx
    jmp .L_j_loop
    
.L_i_next:
    inc %r11
    jmp .L_i_loop
    
.L_end:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
