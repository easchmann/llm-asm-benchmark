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
    sub $32, %rsp
    
    movsd %xmm0, -48(%rbp)  /* alpha on stack */
    movsd %xmm1, -56(%rbp)  /* beta on stack */
    
    mov %rdi, %r12          /* ni */
    mov %rsi, %r13          /* nj */
    mov %rdx, %r14          /* nk */
    mov %rcx, %r15          /* C pointer */
    mov %r8, %rbx           /* A pointer */
    /* r9 = B pointer (keep in r9) */
    
    xor %r10, %r10          /* i = 0 */
    
.L_i_loop:
    cmp %r10, %r12
    jge .L_end
    
    xor %r11, %r11          /* j = 0 */
    
.L_j_loop:
    cmp %r11, %r13
    jge .L_i_next
    
    /* Compute C offset: i*nj + j */
    mov %r10, %rax
    imul %r13, %rax         /* i * nj */
    add %r11, %rax          /* i * nj + j */
    
    /* Load C[i*nj + j] and multiply by beta */
    movsd (%r15,%rax,8), %xmm2
    movsd -56(%rbp), %xmm3  /* beta */
    mulsd %xmm3, %xmm2
    
    /* Initialize dot product accumulator */
    xorpd %xmm4, %xmm4
    xor %rcx, %rcx          /* k = 0 */
    
.L_k_loop:
    cmp %rcx, %r14
    jge .L_k_done
    
    /* Compute A[i*nk + k] offset */
    mov %r10, %rax
    imul %r14, %rax         /* i * nk */
    add %rcx, %rax          /* i * nk + k */
    
    /* Load A[i*nk + k] */
    movsd (%rbx,%rax,8), %xmm5
    
    /* Compute B[k*nj + j] offset */
    mov %rcx, %rax
    imul %r13, %rax         /* k * nj */
    add %r11, %rax          /* k * nj + j */
    
    /* Load B[k*nj + j] */
    movsd (%r9,%rax,8), %xmm6
    
    /* Multiply and accumulate */
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rcx
    jmp .L_k_loop
    
.L_k_done:
    /* Multiply dot product by alpha */
    movsd -48(%rbp), %xmm5  /* alpha */
    mulsd %xmm5, %xmm4
    
    /* Add beta*C */
    addsd %xmm2, %xmm4
    
    /* Store result at C[i*nj + j] */
    mov %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd %xmm4, (%r15,%rax,8)
    
    inc %r11
    jmp .L_j_loop
    
.L_i_next:
    inc %r10
    jmp .L_i_loop
    
.L_end:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
