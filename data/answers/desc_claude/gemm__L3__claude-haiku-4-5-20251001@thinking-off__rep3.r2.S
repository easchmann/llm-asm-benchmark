.globl gemm
.type gemm, @function

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
 *
 * System V AMD64 ABI calling convention:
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
    sub $16, %rsp             /* Allocate space for alpha and beta */
    
    /* Save arguments in callee-saved registers */
    mov %rdi, %r12            /* r12 = ni */
    mov %rsi, %r13            /* r13 = nj */
    mov %rdx, %r14            /* r14 = nk */
    mov %rcx, %r15            /* r15 = C */
    /* r8 = A, r9 = B already set */
    
    /* Save alpha and beta on stack */
    movsd %xmm0, -8(%rbp)     /* [rbp-8] = alpha */
    movsd %xmm1, -16(%rbp)    /* [rbp-16] = beta */
    
    xor %rbx, %rbx            /* rbx = i (loop counter) */
    
.loop_i:
    cmp %r12, %rbx
    jge .end_i
    
    xor %r10, %r10            /* r10 = j (loop counter) */
    
.loop_j:
    cmp %r13, %r10
    jge .end_j
    
    /* Compute C[i*nj + j] */
    pxor %xmm2, %xmm2         /* xmm2 = accumulator for dot product */
    xor %r11, %r11            /* r11 = k (loop counter) */
    
.loop_k:
    cmp %r14, %r11
    jge .end_k
    
    /* Load A[i*nk + k] */
    mov %rbx, %rax
    imul %r14, %rax           /* rax = i * nk */
    add %r11, %rax            /* rax = i * nk + k */
    shl $3, %rax              /* rax = (i * nk + k) * 8 */
    movsd (%r8, %rax), %xmm3  /* xmm3 = A[i*nk + k] */
    
    /* Load B[k*nj + j] */
    mov %r11, %rax
    imul %r13, %rax           /* rax = k * nj */
    add %r10, %rax            /* rax = k * nj + j */
    shl $3, %rax              /* rax = (k * nj + j) * 8 */
    movsd (%r9, %rax), %xmm4  /* xmm4 = B[k*nj + j] */
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3        /* xmm3 = A[i*nk + k] * B[k*nj + j] */
    addsd %xmm3, %xmm2        /* xmm2 += xmm3 */
    
    inc %r11
    jmp .loop_k
    
.end_k:
    /* xmm2 now contains the dot product */
    /* Compute: C[i*nj + j] = beta * C[i*nj + j] + alpha * (dot product) */
    
    /* Calculate address of C[i*nj + j] */
    mov %rbx, %rax
    imul %r13, %rax           /* rax = i * nj */
    add %r10, %rax            /* rax = i * nj + j */
    shl $3, %rax              /* rax = (i * nj + j) * 8 */
    
    /* Load C[i*nj + j] */
    movsd (%r15, %rax), %xmm3
    
    /* Scale C by beta */
    movsd -16(%rbp), %xmm1    /* xmm1 = beta */
    mulsd %xmm1, %xmm3        /* xmm3 = beta * C[i*nj + j] */
    
    /* Scale dot product by alpha */
    movsd -8(%rbp), %xmm1     /* xmm1 = alpha */
    mulsd %xmm1, %xmm2        /* xmm2 = alpha * (dot product) */
    
    /* Add them together */
    addsd %xmm2, %xmm3        /* xmm3 = beta*C + alpha*dot_product */
    
    /* Store result back to C[i*nj + j] */
    movsd %xmm3, (%r15, %rax)
    
    inc %r10
    jmp .loop_j
    
.end_j:
    inc %rbx
    jmp .loop_i
    
.end_i:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemm, .-gemm
