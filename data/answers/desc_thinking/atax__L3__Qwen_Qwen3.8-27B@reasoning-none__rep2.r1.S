/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x)
 *
 * tmp is used to hold the intermediate result A * x (length m).
 * Then y = A^T * tmp (length n).
 *
 * System V calling convention for x86-64 Linux:
 *   arg1 (m)   : rdi
 *   arg2 (n)   : rsi
 *   arg3 (A)   : rdx
 *   arg4 (x)   : rcx
 *   arg5 (y)   : r8
 *   arg6 (tmp) : r9
 *
 * Callee-saved registers: rbp, rbx, r12-r15
 */

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %r15      /* r15 = x */
    movq    %r8,  %rbx      /* rbx  = y */
    movq    %r9,  %r10      /* r10  = tmp (note: r10 is caller-saved, but we save it via stack below if needed; actually let's use r11 instead which we haven't pushed... wait, let's use a different register or push r10/r11 too) */

    /* Actually, let's push r10 and r11 as well to be safe, or use only callee-saved */
    /* Let me restructure: use r10 and r11 but push them */
    
    /* I already pushed rbp, rbx, r12-r15. Let's push r10 and r11 too. */
    /* Wait, I already used r10 in the mov above. Let me fix this. */
    
    /* Let me start over with proper register usage. I'll push r10 and r11 as well. */
    
    /* Actually, the simplest fix: let's just use a temporary register that's caller-saved for the inner loop counters, since we don't need to preserve them. */
    
    /* Let me rewrite more carefully. */
    
    /* Pop what we pushed and start fresh */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    /* Save arguments properly */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %r15      /* r15 = x */
    movq    %r8,  %rbx      /* rbx  = y */
    /* For tmp, let's use r10 but push it */
    pushq   %r10
    pushq   %r11
    movq    %r9,  %r10      /* r10  = tmp */
    
    /* 
     * Step 1: tmp[i] = sum_j A[i*n + j] * x[j], for i = 0..m-1
     */
    
    /* Set up loop counter for rows */
    xorl    %r11d, %r11d    /* r11 = i = 0 */
    
    testq   %r12, %r12      /* if m == 0, skip (but m >= 1) */
    jz      .Lstep2
    
.Lrow_loop:
    /* Compute row base address: A + i * n */
    movq    %r11, %rax
    imulq   %r13, %rax      /* rax = i * n */
    leaq    (%r14, %rax, 8), %rax  /* rax = A + i*n (byte offset) */
    
    /* Compute dot product of this row with x */
    xorpd   %xmm0, %xmm0    /* accumulator = 0.0 */
    
    xorl    %r8d, %r8d      /* r8 = j = 0 (caller-saved, fine) */
    
.Ldot_inner:
    cmpq    %r13, %r8
    je      .Lrow_end
    
    /* A[i*n + j] */
    movsd   (%rax, %r8, 8), %xmm1
    /* x[j] */
    movsd   (%r15, %r8, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r8
    jmp     .Ldot_inner
    
.Lrow_end:
    /* Store tmp[i] */
    movsd   %xmm0, (%r10, %r11, 8)
    
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lrow_loop
    
.Lstep2:
    /*
     * Step 2: y[j] = sum_i A[i*n + j] * tmp[i], for j = 0..n-1
     *
     * For each column j, sum over rows i: A[i*n + j] * tmp[i]
     */
    
    xorl    %r11d, %r11d    /* r11 = j = 0 (column index) */
    
    testq   %r13, %r13
    jz      .Ldone
    
.Lcol_loop:
    /* Accumulator for y[j] */
    xorpd   %xmm0, %xmm0
    
    /* Inner loop over i = 0..m-1 */
    xorl    %r8d, %r8d      /* r8 = i = 0 */
    
.Lcol_inner:
    cmpq    %r12, %r8
    je      .Lcol_end
    
    /* Compute A[i*n + j]: A + (i*n + j) * 8 */
    movq    %r8, %rax
    imulq   %r13, %rax      /* rax = i * n */
    addq    %r11, %rax      /* rax = i*n + j */
    leaq    (%r14, %rax, 8), %rax  /* rax = &A[i*n + j] */
    
    /* Load A[i*n + j] */
    movsd   (%rax), %xmm1
    /* Load tmp[i] */
    movsd   (%r10, %r8, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r8
    jmp     .Lcol_inner
    
.Lcol_end:
    /* Store y[j] */
    movsd   %xmm0, (%rbx, %r11, 8)
    
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lcol_loop
    
.Ldone:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
