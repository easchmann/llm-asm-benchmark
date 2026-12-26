.globl atax
.type atax, @function

/*
 * rdi = m
 * rsi = n
 * rdx = A (pointer to m x n matrix)
 * rcx = x (pointer to n-element vector)
 * r8  = y (pointer to n-element vector)
 * r9  = tmp (pointer to m-element vector)
 */

atax:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          /* r12 = m */
    mov %rsi, %r13          /* r13 = n */
    mov %rdx, %r14          /* r14 = A */
    mov %rcx, %r15          /* r15 = x */
    mov %r8, %rbx           /* rbx = y */
    /* r9 = tmp is already set */
    
    /* Initialize y to zero */
    xor %rax, %rax
    test %r13, %r13
    jz .atax_done
    
    xorpd %xmm0, %xmm0     /* xmm0 = 0.0 */
    xor %rcx, %rcx          /* rcx = j counter */
    
.atax_init_y:
    cmp %rcx, %r13
    jle .atax_init_y_done
    movsd %xmm0, (%rbx, %rcx, 8)
    add $1, %rcx
    jmp .atax_init_y
    
.atax_init_y_done:
    xor %rax, %rax          /* rax = i counter */
    
.atax_i_loop:
    cmp %rax, %r12
    jle .atax_done
    
    /* Compute tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1 */
    xorpd %xmm1, %xmm1     /* xmm1 = tmp[i] accumulator */
    xor %rcx, %rcx          /* rcx = j counter */
    
.atax_tmp_loop:
    cmp %rcx, %r13
    jle .atax_tmp_done
    
    /* Calculate offset: i*n + j */
    mov %rax, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    
    /* Load A[i*n + j] and x[j] */
    movsd (%r14, %rdx, 8), %xmm2
    movsd (%r15, %rcx, 8), %xmm3
    
    /* Multiply and accumulate */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %rcx
    jmp .atax_tmp_loop
    
.atax_tmp_done:
    /* Store tmp[i] */
    movsd %xmm1, (%r9, %rax, 8)
    
    /* Update y[j] += A[i*n + j] * tmp[i] for j = 0..n-1 */
    xor %rcx, %rcx          /* rcx = j counter */
    
.atax_y_loop:
    cmp %rcx, %r13
    jle .atax_y_done
    
    /* Calculate offset: i*n + j */
    mov %rax, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    
    /* Load A[i*n + j] */
    movsd (%r14, %rdx, 8), %xmm2
    
    /* Multiply by tmp[i] */
    mulsd (%r9, %rax, 8), %xmm2
    
    /* Add to y[j] */
    addsd (%rbx, %rcx, 8), %xmm2
    movsd %xmm2, (%rbx, %rcx, 8)
    
    add $1, %rcx
    jmp .atax_y_loop
    
.atax_y_done:
    add $1, %rax
    jmp .atax_i_loop
    
.atax_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
