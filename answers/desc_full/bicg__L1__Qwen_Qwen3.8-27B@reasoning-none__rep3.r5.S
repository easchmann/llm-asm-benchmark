    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    /*
     * System V calling convention for:
     * bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
     * arg1 (m)   = rdi
     * arg2 (n)   = rsi
     * arg3 (A)   = rdx
     * arg4 (s)   = rcx
     * arg5 (q)   = r8
     * arg6 (p)   = r9
     * arg7 (r)   = [rsp+8] at function entry
     */
    
    /* Save arguments to callee-saved registers before modifying stack */
    movq %rdi, %r12         /* r12 = m */
    movq %rsi, %r13         /* r13 = n */
    movq %rdx, %r14         /* r14 = A (base pointer) */
    movq %rcx, %r15         /* r15 = s (base pointer) */
    movq %r8,  %r11         /* r11 = q (base pointer) */
    movq %r9,  %r10         /* r10 = p (base pointer) */
    movq 8(%rsp), %r12      /* Wait, r12 was already used. Let me re-plan. */
    
    /* Let me redo the register allocation more carefully */
    
    /* Restore the stack and redo */
    /* Actually, I need to be more careful. Let me use different registers. */
    
    /* The 7th argument is at [rsp+8] on entry */
    /* Let's use rbp as a general purpose register since we don't have a frame pointer requirement strictly, but we need to save it */
    
    /* Let me restart with cleaner register usage:
       r12 = m
       r13 = n  
       rbx = A
       r14 = s
       r15 = q
       r10 = p
       r11 = r
    */
    
    /* First, let's save the 7th arg properly. At function entry, rsp points to return address, so [rsp+8] is the 7th arg. */
    /* But we haven't pushed anything yet, so let's read it now. */
    
    movq 8(%rsp), %r11      /* r11 = r pointer */
    movq %rdi, %r12         /* r12 = m */
    movq %rsi, %r13         /* r13 = n */
    movq %rdx, %rbx         /* rbx = A */
    movq %rcx, %r14         /* r14 = s */
    movq %r8,  %r15         /* r15 = q */
    movq %r9,  %r10         /* r10 = p */
    
    /* Now we can push callee-saved registers we will modify */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    
    /* r12 = m, r13 = n, rbx = A, r14 = s, r15 = q, r10 = p, r11 = r */
    /* All values are preserved in the stack saves above */
    
    /* Zero s[0..m-1] */
    movq %r14, %rdi         /* rdi = s pointer */
    xorq %rcx, %rcx         /* rcx = j index */
    cmpq %r12, %rcx
    je zero_s_done
    xorpd %xmm0, %xmm0
zero_s_loop:
    movlpd %xmm0, (%rdi)
    addq $8, %rdi
    incq %rcx
    cmpq %r12, %rcx
    jne zero_s_loop
zero_s_done:
    
    /* Main loop over rows i = 0..n-1 */
    xorq %rdi, %rdi         /* rdi = i (row index) */
    cmpq %r13, %rdi
    jge row_loop_done

row_loop:
    /* Compute row pointer: &A[i*m] */
    movq %rdi, %rax
    imulq %r12, %rax        /* rax = i * m */
    shlq $3, %rax           /* rax = i * m * 8 (byte offset) */
    addq %rbx, %rax         /* rax = &A[i][0] */
    
    /* q[i] = sum_j A[i][j] * p[j] */
    xorpd %xmm0, %xmm0      /* xmm0 = accumulator for dot product */
    movq %rax, %rsi         /* rsi = pointer to A[i][j] */
    movq %r10, %r8          /* r8 = pointer to p[j] */
    movq %r12, %rcx         /* rcx = j counter */
    testq %rcx, %rcx
    jle dot_prod_done

dot_prod_loop:
    movlpd (%rsi), %xmm1
    movlpd (%r8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %r8
    decq %rcx
    jg dot_prod_loop
dot_prod_done:
    
    /* Store q[i] = xmm0 */
    /* r15 = q base, rdi = i */
    movq %rdi, %rax
    shlq $3, %rax           /* rax = i * 8 */
    addq %r15, %rax         /* rax = &q[i] */
    movlpd %xmm0, (%rax)
    
    /* Load r[i] */
    /* r11 = r base, rdi = i */
    movq %rdi, %rax
    shlq $3, %rax           /* rax = i * 8 */
    addq %r11, %rax         /* rax = &r[i] */
    movlpd (%rax), %xmm1    /* xmm1 = r[i] */
    
    /* Now iterate j from 0 to m-1:
     * s[j] += r[i] * A[i][j]
     */
    /* rax already points to &A[i][0] from above (before we overwrote it for q store and r load) */
    /* Let me recompute: &A[i][0] */
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax           /* rax = i * m * 8 */
    addq %rbx, %rax         /* rax = &A[i][0] */
    movq %r14, %rsi         /* rsi = s pointer */
    movq %r12, %rcx         /* rcx = m */
    testq %rcx, %rcx
    jle update_s_done

update_s_loop:
    movlpd (%rax), %xmm2    /* A[i][j] */
    mulpd %xmm1, %xmm2      /* r[i] * A[i][j] */
    movlpd (%rsi), %xmm3
    addpd %xmm2, %xmm3
    movlpd %xmm3, (%rsi)
    addq $8, %rax
    addq $8, %rsi
    decq %rcx
    jg update_s_loop
update_s_done:
    
    incq %rdi
    cmpq %r13, %rdi
    jl row_loop

row_loop_done:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
