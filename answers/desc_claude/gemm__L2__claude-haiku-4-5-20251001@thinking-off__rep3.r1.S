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
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    /* Save parameters */
    movq %rdi, %r12            /* r12 = ni */
    movq %rsi, %r13            /* r13 = nj */
    movq %rdx, %r14            /* r14 = nk */
    movsd %xmm0, (%rsp)        /* save alpha on stack */
    movsd %xmm1, -8(%rsp)      /* save beta on stack */
    movq %rcx, %rbx            /* rbx = C */
    movq %r8, %r15             /* r15 = A */
    movq %r9, %r10             /* r10 = B */
    
    /* Precompute nj*8 (stride in bytes for row of C and B) */
    movq %r13, %rax
    salq $3, %rax              /* rax = nj * 8 */
    
    /* Loop over rows of C (i from 0 to ni-1) */
    xorq %r11, %r11            /* r11 = i */
    
.L_i_loop:
    cmpq %r12, %r11
    jge .L_i_end
    
    /* Loop over columns of C (j from 0 to nj-1) */
    xorq %r10, %r10            /* r10 = j */
    
.L_j_loop:
    cmpq %r13, %r10
    jge .L_j_end
    
    /* Compute C[i,j] = alpha * A[i,:] · B[:,j] + beta * C[i,j] */
    
    /* Initialize accumulator to 0 */
    xorpd %xmm2, %xmm2
    
    /* Inner product: A[i,k] * B[k,j] for k = 0..nk-1 */
    xorq %rcx, %rcx            /* rcx = k */
    
.L_k_loop:
    cmpq %r14, %rcx
    jge .L_k_end
    
    /* Compute offset: A[i*nk + k] */
    movq %r11, %rax
    imulq %r14, %rax           /* rax = i * nk */
    addq %rcx, %rax            /* rax = i * nk + k */
    salq $3, %rax              /* rax = (i*nk + k) * 8 */
    movsd (%r15, %rax), %xmm3  /* xmm3 = A[i,k] */
    
    /* Compute offset: B[k*nj + j] */
    movq %rcx, %rax
    imulq %r13, %rax           /* rax = k * nj */
    addq %r10, %rax            /* rax = k * nj + j */
    salq $3, %rax              /* rax = (k*nj + j) * 8 */
    movsd (%r9, %rax), %xmm4   /* xmm4 = B[k,j] */
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rcx
    jmp .L_k_loop
    
.L_k_end:
    /* Now xmm2 = A[i,:] · B[:,j] */
    
    /* Multiply by alpha */
    movsd (%rsp), %xmm0        /* xmm0 = alpha */
    mulsd %xmm0, %xmm2
    
    /* Load C[i,j] and multiply by beta */
    movq %r11, %rax
    imulq %r13, %rax           /* rax = i * nj */
    addq %r10, %rax            /* rax = i * nj + j */
    salq $3, %rax              /* rax = (i*nj + j) * 8 */
    movsd (%rbx, %rax), %xmm3  /* xmm3 = C[i,j] */
    
    movsd -8(%rsp), %xmm1      /* xmm1 = beta */
    mulsd %xmm1, %xmm3
    
    /* Add and store */
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx, %rax)
    
    incq %r10
    jmp .L_j_loop
    
.L_j_end:
    incq %r11
    jmp .L_i_loop
    
.L_i_end:
    /* Restore registers and return */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
