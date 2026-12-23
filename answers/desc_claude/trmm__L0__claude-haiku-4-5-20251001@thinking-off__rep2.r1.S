.globl trmm
.type trmm, @function

/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * rdi = m
 * rsi = n
 * xmm0 = alpha (double)
 * rcx = A (pointer)
 * r8 = B (pointer)
 */

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save parameters in non-volatile registers */
    mov %rdi, %r12          /* m */
    mov %rsi, %r13          /* n */
    movsd %xmm0, -8(%rsp)   /* save alpha on stack */
    sub $8, %rsp            /* adjust stack for alignment */
    mov %rcx, %r14          /* A */
    mov %r8, %r15           /* B */
    
    /* Loop over rows i */
    xor %rbx, %rbx          /* i = 0 */
    
.loop_i:
    cmp %r12, %rbx
    jge .done_i
    
    /* Loop over columns j */
    xor %r10, %r10          /* j = 0 */
    
.loop_j:
    cmp %r13, %r10
    jge .done_j
    
    /* Calculate index: i*n + j */
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    
    /* Load B[i*n + j] */
    movsd (%r15, %rax, 8), %xmm0
    
    /* Inner loop: k = i+1 to m-1 */
    mov %rbx, %r9
    add $1, %r9             /* k = i+1 */
    
.loop_k:
    cmp %r12, %r9
    jge .done_k
    
    /* Calculate A[k*m + i] */
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    /* Calculate B[k*n + j] */
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    
    /* Load A[k*m + i] and B[k*n + j] */
    movsd (%r14, %rax, 8), %xmm1
    movsd (%r15, %rcx, 8), %xmm2
    
    /* B[i*n + j] += A[k*m + i] * B[k*n + j] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %r9
    jmp .loop_k
    
.done_k:
    /* B[i*n + j] = alpha * B[i*n + j] */
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    /* Calculate index for storing: i*n + j */
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    
    /* Store result back */
    movsd %xmm0, (%r15, %rax, 8)
    
    add $1, %r10
    jmp .loop_j
    
.done_j:
    add $1, %rbx
    jmp .loop_i
    
.done_i:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
