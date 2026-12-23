.globl jacobi1d

/*
 * x86-64 implementation of jacobi1d
 * 
 * Calling convention (System V AMD64 ABI):
 * rdi = tsteps (number of time steps)
 * rsi = n (array length)
 * rdx = A (pointer to array A)
 * rcx = B (pointer to array B)
 * 
 * The function performs tsteps iterations of:
 * 1. Update B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in 1..n-2
 * 2. Update A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in 1..n-2
 */

jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    /* Save arguments */
    movq %rdi, %r12        /* tsteps */
    movq %rsi, %r13        /* n */
    movq %rdx, %r14        /* A */
    movq %rcx, %rbx        /* B */
    
    /* Check if n < 3 */
    cmpq $3, %r13
    jl .done
    
    /* Check if tsteps < 1 */
    cmpq $1, %r12
    jl .done
    
    /* Loop tsteps times */
    xorq %r8, %r8          /* step counter */
    
.step_loop:
    cmpq %r12, %r8
    jge .done
    
    /* Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in 1..n-2 */
    movq $1, %r9           /* i = 1 */
    
.update_b_loop:
    movq %r13, %r10
    subq $2, %r10          /* n-2 */
    cmpq %r10, %r9
    jg .update_a_start
    
    /* Load A[i-1], A[i], A[i+1] */
    movq %r9, %rax
    subq $1, %rax
    movsd -8(%r14,%rax,8), %xmm0   /* A[i-1] */
    
    movsd (%r14,%r9,8), %xmm1      /* A[i] */
    
    movq %r9, %rax
    addq $1, %rax
    movsd (%r14,%rax,8), %xmm2     /* A[i+1] */
    
    /* Add them: xmm0 = A[i-1] + A[i] + A[i+1] */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    /* Divide by 3.0 */
    movsd .const_div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    /* Store in B[i] */
    movsd %xmm0, (%rbx,%r9,8)
    
    incq %r9
    jmp .update_b_loop
    
.update_a_start:
    /* Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in 1..n-2 */
    movq $1, %r9           /* i = 1 */
    
.update_a_loop:
    movq %r13, %r10
    subq $2, %r10          /* n-2 */
    cmpq %r10, %r9
    jg .next_step
    
    /* Load B[i-1], B[i], B[i+1] */
    movq %r9, %rax
    subq $1, %rax
    movsd -8(%rbx,%rax,8), %xmm0   /* B[i-1] */
    
    movsd (%rbx,%r9,8), %xmm1      /* B[i] */
    
    movq %r9, %rax
    addq $1, %rax
    movsd (%rbx,%rax,8), %xmm2     /* B[i+1] */
    
    /* Add them: xmm0 = B[i-1] + B[i] + B[i+1] */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    /* Divide by 3.0 */
    movsd .const_div3(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    /* Store in A[i] */
    movsd %xmm0, (%r14,%r9,8)
    
    incq %r9
    jmp .update_a_loop
    
.next_step:
    incq %r8
    jmp .step_loop
    
.done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.const_div3:
    .double 3.0
