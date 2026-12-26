.globl jacobi1d
.type jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * 
 * Arguments (System V AMD64 calling convention):
 *   rdi = tsteps (number of timesteps)
 *   rsi = n (array size)
 *   rdx = A (input/output array)
 *   rcx = B (input/output array)
 *
 * Algorithm:
 * For each timestep:
 *   1. Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for 1 <= i <= n-2
 *   2. Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for 1 <= i <= n-2
 */

jacobi1d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    /* Save arguments */
    mov %rdi, %r12      /* tsteps */
    mov %rsi, %r13     /* n */
    mov %rdx, %r14     /* A */
    mov %rcx, %rbx     /* B */
    
    /* Check if tsteps <= 0 or n < 3 */
    test %r12, %r12
    jle .done
    cmp $3, %r13
    jl .done
    
    /* Outer loop: for each timestep */
    xor %r8, %r8       /* timestep counter */
    
.tstep_loop:
    cmp %r8, %r12
    je .done
    
    /* First half: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for 1 <= i <= n-2 */
    mov $1, %r9        /* i = 1 */
    
.b_loop:
    mov %r13, %r10
    sub $2, %r10       /* n - 2 */
    cmp %r9, %r10
    jl .b_loop_end
    
    /* Load A[i-1], A[i], A[i+1] */
    mov %r9, %r10
    dec %r10           /* i-1 */
    movsd (%r14,%r10,8), %xmm0  /* A[i-1] */
    movsd (%r14,%r9,8), %xmm1   /* A[i] */
    mov %r9, %r10
    inc %r10           /* i+1 */
    movsd (%r14,%r10,8), %xmm2  /* A[i+1] */
    
    /* Sum and divide by 3 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .LC0(%rip), %xmm1     /* 1/3 constant */
    mulsd %xmm1, %xmm0
    
    /* Store in B[i] */
    movsd %xmm0, (%rbx,%r9,8)
    
    inc %r9
    jmp .b_loop
    
.b_loop_end:
    /* Second half: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for 1 <= i <= n-2 */
    mov $1, %r9        /* i = 1 */
    
.a_loop:
    mov %r13, %r10
    sub $2, %r10       /* n - 2 */
    cmp %r9, %r10
    jl .a_loop_end
    
    /* Load B[i-1], B[i], B[i+1] */
    mov %r9, %r10
    dec %r10           /* i-1 */
    movsd (%rbx,%r10,8), %xmm0  /* B[i-1] */
    movsd (%rbx,%r9,8), %xmm1   /* B[i] */
    mov %r9, %r10
    inc %r10           /* i+1 */
    movsd (%rbx,%r10,8), %xmm2  /* B[i+1] */
    
    /* Sum and divide by 3 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .LC0(%rip), %xmm1     /* 1/3 constant */
    mulsd %xmm1, %xmm0
    
    /* Store in A[i] */
    movsd %xmm0, (%r14,%r9,8)
    
    inc %r9
    jmp .a_loop
    
.a_loop_end:
    inc %r8
    jmp .tstep_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.33333333333333331    /* 1/3 */
