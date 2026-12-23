.globl gemm

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
 * 
 * Calling convention (System V AMD64 ABI):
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
    
    /* Arguments in calling convention order */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    movsd %xmm0, -8(%rsp) /* alpha on stack */
    sub $8, %rsp
    movsd %xmm1, -8(%rsp) /* beta on stack */
    sub $8, %rsp
    mov %rcx, %r15        /* C pointer */
    mov %r8, %rbx         /* A pointer */
    
    /* r9 already contains B pointer */
    
    /* Check if sizes are valid */
    test %r12, %r12
    jle .L_end
    test %r13, %r13
    jle .L_end
    test %r14, %r14
    jle .L_end
    
    xor %r10, %r10        /* i = 0 */
.L_i_loop:
    cmp %r10, %r12
    jge .L_end
    
    xor %r11, %r11        /* j = 0 */
.L_j_loop:
    cmp %r11, %r13
    jge .L_i_next
    
    /* Compute C[i*nj + j] = alpha * dot(A[i*nk:], B[:*nj + j]) + beta * C[i*nj + j] */
    
    /* Load C[i*nj + j] and multiply by beta */
    mov %r10, %rax
    imul %r13, %rax       /* i * nj */
    add %r11, %rax        /* i * nj + j */
    
    movsd (%r15,%rax,8), %xmm2  /* C[i*nj + j] in xmm2 */
    movsd -16(%rsp), %xmm3      /* beta */
    mulsd %xmm3, %xmm2         /* beta * C[i*nj + j] */
    
    /* Compute dot product: sum of A[i*nk + k] * B[k*nj + j] for k = 0..nk-1 */
    xorpd %xmm4, %xmm4         /* accumulator = 0 */
    xor %rcx, %rcx              /* k = 0 */
    
.L_k_loop:
    cmp %rcx, %r14
    jge .L_k_done
    
    /* A[i*nk + k] */
    mov %r10, %rax
    imul %r14, %rax       /* i * nk */
    add %rcx, %rax        /* i * nk + k */
    movsd (%rbx,%rax,8), %xmm5
    
    /* B[k*nj + j] */
    mov %rcx, %rax
    imul %r13, %rax       /* k * nj */
    add %r11, %rax        /* k * nj + j */
    movsd (%r9,%rax,8), %xmm6
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rcx
    jmp .L_k_loop
    
.L_k_done:
    /* xmm4 = dot product */
    /* Multiply by alpha and add beta*C */
    movsd -24(%rsp), %xmm5      /* alpha */
    mulsd %xmm5, %xmm4
    addsd %xmm2, %xmm4
    
    /* Store result: C[i*nj + j] = xmm4 */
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
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
