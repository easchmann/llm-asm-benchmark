/* x86-64 assembly implementation of syrk function
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Arguments (System V calling convention):
 * rdi = n (number of rows/cols in C)
 * rsi = m (number of columns in A)
 * xmm0 = alpha
 * xmm1 = beta
 * rdx = C (pointer to C matrix)
 * rcx = A (pointer to A matrix)
 */

.globl syrk
.type syrk, @function

syrk:
    push %rbp
    mov %rsp, %rbp
    push %r15
    push %r14
    push %r13
    push %r12
    push %rbx
    sub $16, %rsp                /* Align stack to 16 bytes and reserve space */
    
    /* Save arguments */
    mov %rdi, %r12              /* r12 = n */
    mov %rsi, %r13              /* r13 = m */
    movsd %xmm0, 0(%rsp)        /* save alpha on stack */
    movsd %xmm1, 8(%rsp)        /* save beta on stack */
    mov %rdx, %r14              /* r14 = C */
    mov %rcx, %r15              /* r15 = A */
    
    /* Check if n <= 0 or m <= 0 */
    cmp $0, %r12
    jle .done
    cmp $0, %r13
    jle .done
    
    xor %r8, %r8                /* r8 = i (row index) */
    
.loop_i:
    cmp %r12, %r8
    jge .done
    
    xor %r9, %r9                /* r9 = j (column index) */
    
.loop_j:
    cmp %r8, %r9
    jg .next_i
    
    /* Calculate index: C[i][j] is at C + (i*n + j)*8 */
    mov %r8, %rax
    imul %r12, %rax             /* rax = i*n */
    add %r9, %rax               /* rax = i*n + j */
    lea (%r14, %rax, 8), %rbx   /* rbx = &C[i][j] */
    
    /* Load C[i][j] */
    movsd (%rbx), %xmm2         /* xmm2 = C[i][j] */
    
    /* Multiply by beta */
    movsd 8(%rsp), %xmm3        /* xmm3 = beta */
    mulsd %xmm3, %xmm2          /* xmm2 = beta * C[i][j] */
    
    /* Compute sum: alpha * sum over k of A[i][k] * A[j][k] */
    xorpd %xmm4, %xmm4          /* xmm4 = 0.0 (accumulator for sum) */
    xor %r10, %r10              /* r10 = k (inner loop counter) */
    
.loop_k:
    cmp %r13, %r10
    jge .end_k_loop
    
    /* Calculate A[i][k]: A + (i*m + k)*8 */
    mov %r8, %rax
    imul %r13, %rax             /* rax = i*m */
    add %r10, %rax              /* rax = i*m + k */
    movsd (%r15, %rax, 8), %xmm5 /* xmm5 = A[i][k] */
    
    /* Calculate A[j][k]: A + (j*m + k)*8 */
    mov %r9, %rax
    imul %r13, %rax             /* rax = j*m */
    add %r10, %rax              /* rax = j*m + k */
    movsd (%r15, %rax, 8), %xmm6 /* xmm6 = A[j][k] */
    
    /* Multiply A[i][k] * A[j][k] and add to accumulator */
    mulsd %xmm6, %xmm5          /* xmm5 = A[i][k] * A[j][k] */
    addsd %xmm5, %xmm4          /* xmm4 += A[i][k] * A[j][k] */
    
    inc %r10
    jmp .loop_k
    
.end_k_loop:
    /* Multiply sum by alpha */
    movsd 0(%rsp), %xmm5        /* xmm5 = alpha */
    mulsd %xmm5, %xmm4          /* xmm4 = alpha * sum */
    
    /* Add beta*C[i][j] to result */
    addsd %xmm2, %xmm4          /* xmm4 = beta*C[i][j] + alpha*sum */
    
    /* Store result back to C[i][j] */
    movsd %xmm4, (%rbx)
    
    inc %r9
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %rbx
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    pop %rbp
    ret
