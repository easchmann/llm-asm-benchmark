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
    subq $32, %rsp          /* Allocate space for alpha, beta, and align stack */
    
    /* Save arguments in stack space */
    movsd %xmm0, -8(%rbp)   /* [rbp-8] = alpha */
    movsd %xmm1, -16(%rbp)  /* [rbp-16] = beta */
    movq %rdi, -24(%rbp)    /* [rbp-24] = n */
    movq %rsi, -32(%rbp)    /* [rbp-32] = m */
    
    /* rdi = n, rsi = m, rdx = C, rcx = A */
    
    /* Check if n <= 0 */
    cmpq $0, %rdi
    jle .Lend
    
    /* Main loop: for i from 0 to n-1 */
    xorq %r8, %r8           /* r8 = i */
    
.Lrow_loop:
    cmpq %rdi, %r8
    jge .Lend
    
    /* Inner loop: for j from 0 to i (lower triangle) */
    xorq %r9, %r9           /* r9 = j */
    
.Lcol_loop:
    cmpq %r8, %r9
    jg .Lnext_row
    
    /* Compute C[i*n + j] = beta * C[i*n + j] + alpha * dot(A[i,:], A[j,:]) */
    
    /* Calculate offset: i*n + j */
    movq %r8, %rax
    imulq %rdi, %rax        /* rax = i * n */
    addq %r9, %rax          /* rax = i * n + j */
    
    /* Load C[i,j] and multiply by beta */
    movsd (%rdx, %rax, 8), %xmm2   /* xmm2 = C[i,j] */
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2              /* xmm2 = beta * C[i,j] */
    
    /* Compute dot product: A[i,:] . A[j,:] */
    xorq %r10, %r10         /* r10 = k */
    xorpd %xmm4, %xmm4      /* xmm4 = sum */
    
.Ldot_loop:
    cmpq %rsi, %r10
    jge .Ldot_done
    
    /* Load A[i,k] at offset i*m + k */
    movq %r8, %rax
    imulq %rsi, %rax        /* rax = i * m */
    addq %r10, %rax         /* rax = i * m + k */
    movsd (%rcx, %rax, 8), %xmm5   /* xmm5 = A[i,k] */
    
    /* Load A[j,k] at offset j*m + k */
    movq %r9, %rax
    imulq %rsi, %rax        /* rax = j * m */
    addq %r10, %rax         /* rax = j * m + k */
    movsd (%rcx, %rax, 8), %xmm6   /* xmm6 = A[j,k] */
    
    /* Multiply and accumulate */
    mulsd %xmm6, %xmm5      /* xmm5 = A[i,k] * A[j,k] */
    addsd %xmm5, %xmm4      /* xmm4 += product */
    
    incq %r10
    jmp .Ldot_loop
    
.Ldot_done:
    /* Multiply dot product by alpha and add to beta*C[i,j] */
    movsd -8(%rbp), %xmm3
    mulsd %xmm3, %xmm4      /* xmm4 = alpha * sum */
    addsd %xmm4, %xmm2      /* xmm2 = beta*C[i,j] + alpha*sum */
    
    /* Store result back: C[i*n + j] */
    movq %r8, %rax
    imulq %rdi, %rax        /* rax = i * n */
    addq %r9, %rax          /* rax = i * n + j */
    movsd %xmm2, (%rdx, %rax, 8)
    
    incq %r9
    jmp .Lcol_loop
    
.Lnext_row:
    incq %r8
    jmp .Lrow_loop
    
.Lend:
    movq %rbp, %rsp
    popq %rbp
    ret
