/* x86-64 assembly implementation of syrk function */
.globl syrk
.text

/*
 * syrk: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Arguments (System V calling convention):
 *   rdi = n (number of rows/cols in C)
 *   rsi = m (number of cols in A)
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C (pointer to n x n matrix, row-major)
 *   rcx = A (pointer to n x m matrix, row-major)
 * 
 * Computes: C = alpha * A * A^T + beta * C (lower triangle only)
 */

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12      /* r12 = n */
    mov %rsi, %r13     /* r13 = m */
    mov %rdx, %r14     /* r14 = C */
    mov %rcx, %r15     /* r15 = A */
    sub $16, %rsp
    movsd %xmm0, (%rsp)     /* save alpha on stack */
    movsd %xmm1, 8(%rsp)    /* save beta on stack */
    
    /* Check if n < 1 or m < 1 */
    test %r12, %r12
    jle .Lend
    test %r13, %r13
    jle .Lend
    
    /* Loop over rows i */
    xor %rbx, %rbx      /* rbx = i (row index) */
    
.Loopi:
    cmp %rbx, %r12
    jle .Lend
    
    /* Loop over columns j (j <= i for lower triangle) */
    xor %r8, %r8        /* r8 = j (column index) */
    
.Loopj:
    cmp %r8, %rbx
    jg .Lnext_i
    
    /* Compute C[i,j] = alpha * sum_k(A[i,k] * A[j,k]) + beta * C[i,j] */
    /* Calculate addresses: C_ij at rdx + (i*n + j)*8 */
    /*                      A_i at rcx + i*m*8 */
    /*                      A_j at rcx + j*m*8 */
    
    mov %rbx, %rax
    imul %r12, %rax     /* rax = i * n */
    add %r8, %rax       /* rax = i * n + j */
    lea (%r14, %rax, 8), %r9   /* r9 = &C[i,j] */
    
    mov %rbx, %rax
    imul %r13, %rax     /* rax = i * m */
    lea (%r15, %rax, 8), %r10  /* r10 = &A[i,0] */
    
    mov %r8, %rax
    imul %r13, %rax     /* rax = j * m */
    lea (%r15, %rax, 8), %r11  /* r11 = &A[j,0] */
    
    /* Compute dot product: sum_k(A[i,k] * A[j,k]) */
    xorpd %xmm2, %xmm2 /* xmm2 = 0.0 (accumulator) */
    
    xor %rax, %rax      /* rax = k (inner loop counter) */
    
.Loopk:
    cmp %rax, %r13
    jle .Lk_done
    
    /* Load A[i,k] and A[j,k] */
    movsd (%r10, %rax, 8), %xmm3   /* xmm3 = A[i,k] */
    movsd (%r11, %rax, 8), %xmm4   /* xmm4 = A[j,k] */
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp .Loopk
    
.Lk_done:
    /* xmm2 now contains dot product */
    /* Load alpha and compute alpha * dot_product */
    movsd (%rsp), %xmm3  /* xmm3 = alpha */
    mulsd %xmm3, %xmm2     /* xmm2 = alpha * dot_product */
    
    /* Load C[i,j] and beta */
    movsd (%r9), %xmm3     /* xmm3 = C[i,j] */
    movsd 8(%rsp), %xmm4   /* xmm4 = beta */
    
    /* Compute beta * C[i,j] */
    mulsd %xmm4, %xmm3     /* xmm3 = beta * C[i,j] */
    
    /* Add: alpha * dot + beta * C[i,j] */
    addsd %xmm3, %xmm2
    
    /* Store result back to C[i,j] */
    movsd %xmm2, (%r9)
    
    /* Next j */
    inc %r8
    jmp .Loopj
    
.Lnext_i:
    inc %rbx
    jmp .Loopi
    
.Lend:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
