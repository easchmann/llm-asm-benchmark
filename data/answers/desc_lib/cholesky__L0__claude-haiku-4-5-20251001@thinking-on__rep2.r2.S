.globl cholesky

cholesky:
    /* rdi = n, rsi = A (pointer to matrix) */
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jle .return_zero
    
    movq %rdi, %r12        /* r12 = n */
    xorq %r13, %r13        /* j = 0 */
    
.j_loop:
    cmpq %r12, %r13
    jge .return_zero
    
    /* d = A[j*n + j] */
    movq %r13, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    /* for k = 0 to j-1: d -= A[j*n + k] * A[j*n + k] */
    xorq %r15, %r15
    
.k_loop_1:
    cmpq %r13, %r15
    jge .k_loop_1_end
    
    movq %r13, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    incq %r15
    jmp .k_loop_1
    
.k_loop_1_end:
    /* check if d > 0 */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .not_positive
    
    /* d = sqrt(d) */
    sqrtsd %xmm0, %xmm0
    
    /* A[j*n + j] = d */
    movq %r13, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movsd %xmm0, (%rsi, %rax, 8)
    
    /* for i = j+1 to n-1 */
    movq %r13, %r14
    incq %r14
    
.i_loop:
    cmpq %r12, %r14
    jge .i_loop_end
    
    /* s = A[i*n + j] */
    movq %r14, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movsd (%rsi, %rax, 8), %xmm2
    
    /* for k = 0 to j-1: s -= A[i*n + k] * A[j*n + k] */
    xorq %r15, %r15
    
.k_loop_2:
    cmpq %r13, %r15
    jge .k_loop_2_end
    
    movq %r14, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    movq %r13, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%rsi, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    incq %r15
    jmp .k_loop_2
    
.k_loop_2_end:
    /* A[i*n + j] = s / d */
    divsd %xmm0, %xmm2
    movq %r14, %rax
    imulq %r12, %rax
    addq %r13, %rax
    movsd %xmm2, (%rsi, %rax, 8)
    
    incq %r14
    jmp .i_loop
    
.i_loop_end:
    incq %r13
    jmp .j_loop
    
.not_positive:
    movq %r13, %rax
    incq %rax
    jmp .done
    
.return_zero:
    xorq %rax, %rax
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
