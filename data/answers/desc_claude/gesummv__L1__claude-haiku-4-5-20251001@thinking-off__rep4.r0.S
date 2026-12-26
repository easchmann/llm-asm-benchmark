/* x86-64 assembly implementation of gesummv
 * void gesummv(long n, double alpha, double beta, const double *A, 
 *              const double *B, double *tmp, const double *x, double *y)
 * 
 * Arguments (System V calling convention):
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = B
 * rcx = tmp
 * r8 = x
 * r9 = y
 */

.globl gesummv
.type gesummv, @function

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12          /* r12 = n */
    movsd %xmm0, -8(%rbp)   /* save alpha on stack */
    movsd %xmm1, -16(%rbp)  /* save beta on stack */
    mov %rsi, %r13          /* r13 = A */
    mov %rdx, %r14          /* r14 = B */
    mov %rcx, %r15          /* r15 = tmp */
    /* r8 = x (already in place) */
    /* r9 = y (already in place) */
    
    xor %rbx, %rbx          /* rbx = i (loop counter) */
    
.loop_i:
    cmp %r12, %rbx
    jge .done
    
    /* Initialize tmp[i] and y[i] accumulators */
    xorpd %xmm2, %xmm2     /* xmm2 = 0.0 (tmp[i] accumulator) */
    xorpd %xmm3, %xmm3     /* xmm3 = 0.0 (y[i] accumulator) */
    
    xor %rcx, %rcx          /* rcx = j (inner loop counter) */
    
.loop_j:
    cmp %r12, %rcx
    jge .end_j
    
    /* Load x[j] */
    movsd (%r8, %rcx, 8), %xmm4
    
    /* Compute A[i][j] index: i*n + j */
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax
    
    /* Load A[i][j] and multiply by x[j] */
    movsd (%r13, %rax, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2     /* tmp[i] += A[i][j] * x[j] */
    
    /* Load B[i][j] and multiply by x[j] */
    movsd (%r14, %rax, 8), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3     /* y[i] += B[i][j] * x[j] */
    
    inc %rcx
    jmp .loop_j
    
.end_j:
    /* Store tmp[i] */
    movsd %xmm2, (%r15, %rbx, 8)
    
    /* Compute y[i] = alpha * tmp[i] + beta * y[i] */
    movsd -8(%rbp), %xmm0  /* load alpha */
    movsd -16(%rbp), %xmm1 /* load beta */
    
    movsd %xmm2, %xmm4     /* xmm4 = tmp[i] */
    mulsd %xmm0, %xmm4     /* xmm4 = alpha * tmp[i] */
    
    mulsd %xmm1, %xmm3     /* xmm3 = beta * y[i] */
    addsd %xmm3, %xmm4     /* xmm4 = alpha * tmp[i] + beta * y[i] */
    
    /* Store y[i] */
    movsd %xmm4, (%r9, %rbx, 8)
    
    inc %rbx
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
