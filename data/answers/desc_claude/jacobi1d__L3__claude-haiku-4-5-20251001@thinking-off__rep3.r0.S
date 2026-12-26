.global jacobi1d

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
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    
    /* Save arguments */
    mov r12, rdi        /* tsteps */
    mov r13, rsi        /* n */
    mov r14, rdx        /* A */
    mov rbx, rcx        /* B */
    
    /* Check if n < 3 */
    cmp r13, 3
    jl .done
    
    /* Check if tsteps < 1 */
    cmp r12, 1
    jl .done
    
    /* Loop tsteps times */
    xor r8, r8          /* step counter */
    
.step_loop:
    cmp r8, r12
    jge .done
    
    /* Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in 1..n-2 */
    xor r9, r9          /* i = 1 */
    
.update_b_loop:
    mov r10, r13
    sub r10, 2          /* n-2 */
    cmp r9, r10
    jg .update_a_start
    
    /* Load A[i-1], A[i], A[i+1] */
    lea rax, [r14 + r9*8 - 8]  /* A[i-1] */
    movsd xmm0, [rax]
    
    lea rax, [r14 + r9*8]       /* A[i] */
    movsd xmm1, [rax]
    
    lea rax, [r14 + r9*8 + 8]   /* A[i+1] */
    movsd xmm2, [rax]
    
    /* Add them: xmm0 = A[i-1] + A[i] + A[i+1] */
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    /* Divide by 3.0 */
    movsd xmm1, [rel .const_div3]
    divsd xmm0, xmm1
    
    /* Store in B[i] */
    lea rax, [rbx + r9*8]
    movsd [rax], xmm0
    
    inc r9
    jmp .update_b_loop
    
.update_a_start:
    /* Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in 1..n-2 */
    xor r9, r9          /* i = 1 */
    
.update_a_loop:
    mov r10, r13
    sub r10, 2          /* n-2 */
    cmp r9, r10
    jg .next_step
    
    /* Load B[i-1], B[i], B[i+1] */
    lea rax, [rbx + r9*8 - 8]   /* B[i-1] */
    movsd xmm0, [rax]
    
    lea rax, [rbx + r9*8]        /* B[i] */
    movsd xmm1, [rax]
    
    lea rax, [rbx + r9*8 + 8]    /* B[i+1] */
    movsd xmm2, [rax]
    
    /* Add them: xmm0 = B[i-1] + B[i] + B[i+1] */
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    /* Divide by 3.0 */
    movsd xmm1, [rel .const_div3]
    divsd xmm0, xmm1
    
    /* Store in A[i] */
    lea rax, [r14 + r9*8]
    movsd [rax], xmm0
    
    inc r9
    jmp .update_a_loop
    
.next_step:
    inc r8
    jmp .step_loop
    
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.const_div3:
    .double 3.0
