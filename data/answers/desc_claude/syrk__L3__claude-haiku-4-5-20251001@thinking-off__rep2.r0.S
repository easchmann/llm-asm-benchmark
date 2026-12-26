/* x86-64 assembly implementation of syrk function
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = m
 * xmm0 = alpha
 * xmm1 = beta
 * rdx = C (pointer)
 * rcx = A (pointer)
 */

.globl syrk
.type syrk, @function
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Save arguments */
    movq %rdi, %r12        /* r12 = n */
    movq %rsi, %r13        /* r13 = m */
    movsd %xmm0, -8(%rsp)  /* Save alpha on stack */
    movsd %xmm1, -16(%rsp) /* Save beta on stack */
    subq $16, %rsp
    movq %rdx, %r14        /* r14 = C */
    movq %rcx, %r15        /* r15 = A */
    
    /* Check if n <= 0 */
    cmpq $0, %r12
    jle .Lend
    
    /* Process lower triangle: for i from 0 to n-1 */
    xorq %r8, %r8          /* r8 = i */
    
.Lrow_loop:
    cmpq %r12, %r8
    jge .Lend
    
    /* For each row i, process columns j from 0 to i */
    xorq %r9, %r9          /* r9 = j */
    
.Lcol_loop:
    cmpq %r8, %r9
    jg .Lnext_row
    
    /* Compute C[i,j] = beta * C[i,j] + alpha * sum(A[i,k] * A[j,k] for k in 0..m-1) */
    
    /* Load C[i,j] */
    movq %r8, %rax
    imulq %r12, %rax       /* rax = i * n */
    addq %r9, %rax         /* rax = i * n + j */
    movsd (%r14, %rax, 8), %xmm2  /* xmm2 = C[i,j] */
    
    /* Load beta and multiply */
    movsd -16(%rsp), %xmm3
    mulsd %xmm3, %xmm2     /* xmm2 = beta * C[i,j] */
    
    /* Compute dot product: A[i,:] . A[j,:] */
    xorq %r10, %r10        /* r10 = k */
    xorpd %xmm4, %xmm4     /* xmm4 = sum */
    
.Ldot_loop:
    cmpq %r13, %r10
    jge .Ldot_done
    
    /* Load A[i,k] */
    movq %r8, %rax
    imulq %r13, %rax       /* rax = i * m */
    addq %r10, %rax        /* rax = i * m + k */
    movsd (%r15, %rax, 8), %xmm5  /* xmm5 = A[i,k] */
    
    /* Load A[j,k] */
    movq %r9, %rax
    imulq %r13, %rax       /* rax = j * m */
    addq %r10, %rax        /* rax = j * m + k */
    movsd (%r15, %rax, 8), %xmm6  /* xmm6 = A[j,k] */
    
    /* Multiply and accumulate */
    mulsd %xmm6, %xmm5     /* xmm5 = A[i,k] * A[j,k] */
    addsd %xmm5, %xmm4     /* xmm4 += A[i,k] * A[j,k] */
    
    incq %r10
    jmp .Ldot_loop
    
.Ldot_done:
    /* Multiply dot product by alpha */
    movsd -8(%rsp), %xmm3
    mulsd %xmm3, %xmm4     /* xmm4 = alpha * sum */
    
    /* Add to beta * C[i,j] */
    addsd %xmm4, %xmm2     /* xmm2 = beta * C[i,j] + alpha * sum */
    
    /* Store result back to C[i,j] */
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movsd %xmm2, (%r14, %rax, 8)
    
    incq %r9
    jmp .Lcol_loop
    
.Lnext_row:
    incq %r8
    jmp .Lrow_loop
    
.Lend:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
