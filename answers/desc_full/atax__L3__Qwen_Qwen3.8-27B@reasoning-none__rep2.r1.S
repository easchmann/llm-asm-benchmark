/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x)
 *
 * System V x86-64 calling convention:
 *   %rdi = m
 *   %rsi = n
 *   %rdx = A
 *   %rcx = x
 *   %r8  = y
 *   %r9  = tmp
 */

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %rbx      /* rbx = x */
    movq    %r8,  %r15      /* r15 = y */
    movq    %r9,  %r14      /* wait, r14 is A, need another register for tmp */
    
    /* Let me redo the register allocation */
    /* r12 = m, r13 = n, r14 = A, rbx = x, r15 = y, r12 was m... */
    /* I need a register for tmp. Let me use %rsi or save it differently */
    
    /* Actually let me be more careful with registers */
    /* Callee saved: rbx, rbp, r12, r13, r14, r15 */
    /* Arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp */
    
    /* Let me re-save: */
    /* m -> r12, n -> r13, A -> r14, x -> rbx, y -> r15, tmp -> rsi? No, rsi is caller-saved but we can use it if we save it... */
    /* Actually simpler: just save tmp in a callee-saved reg too. We have r12,r13,r14,r15,rbx,rbp. That's 6. We need 6 values. */
    /* m=r12, n=r13, A=r14, x=rbx, y=r15, tmp=? We need one more. Use rsi after saving? No. */
    /* Let me use: m=r12, n=r13, A=r14, x=rbx, y=r15, and store tmp pointer and reload it, or use rsi as a local. */
    /* Actually rsi is caller-saved so we can clobber it. But we need the value of tmp. Let me just push it or use a memory slot. */
    
    /* Simpler approach: save all to callee saved regs. We have 6 callee-saved general purpose regs available for this purpose:
       rbx, r12, r13, r14, r15, and we can use rsi/rbx combo... 
       Actually: rbx, r12, r13, r14, r15 = 5 registers. We need 6 values (m,n,A,x,y,tmp).
       One option: don't save one, compute on the fly, or use a stack slot. */
    
    /* Let me just use a stack slot for tmp pointer */
    movq    %r9, -8(%rbp)   /* store tmp pointer on stack */
    
    /*
     * Step 1: tmp = A * x
     * tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     * i ranges 0..m-1, j ranges 0..n-1
     */
    /* r12 = m, r13 = n, r14 = A, rbx = x */
    
    /* Outer loop over i = 0 to m-1 */
    movq    $0, %r12        /* r12 = i = 0 */
    
step1_outer:
    /* Check if i < m... wait, I overwrote m in r12. Let me use a different approach */
    
    /* I'll use a counter approach: loop m times */
    movq    %rdi, %r13      /* r13 = m (temporarily, I'll restore later) */
    /* Wait, this is getting messy. Let me restart cleanly. */

/* Complete rewrite with clean register allocation:
   Save: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
   Use:  rbx, r12, r13, r14, r15 for 5 of them, and stack for the 6th (tmp)
   Or:   m->r12, n->r13, A->r14, x->rbx, y->r15, tmp->stack slot
*/

    /* Let me restart the function body properly */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %rbx      /* rbx = x */
    movq    %r8,  %r15      /* r15 = y */
    movq    %r9,  -8(%rbp)  /* tmp on stack */

    /*
     * Step 1: tmp = A * x
     * For i in 0..m-1:
     *   acc = 0
     *   for j in 0..n-1:
     *     acc += A[i*n + j] * x[j]
     *   tmp[i] = acc
     */
    xorq    %rax, %rax      /* rax = i = 0 */
    
s1_outer:
    cmpq    %r12, %rax
    jge     s1_done
    /* rax = i, r12 = m, r13 = n, r14 = A, rbx = x */
    
    xorpd   %xmm0, %xmm0    /* acc = 0 */
    xorq    %rcx, %rcx      /* rcx = j = 0 */
    
    /* Compute base pointer for row i: A + i*n */
    movq    %rax, %rdi
    imulq   %r13, %rdi      /* rdi = i * n */
    addq    %r14, %rdi      /* rdi = &A[i*n] */
    
s1_inner:
    cmpq    %r13, %rcx
    jge     s1_store
    /* rdi = &A[i*n + rcx], rbx + rcx*8 = &x[rcx] */
    
    leaq    (%rbx, %rcx, 8), %rsi   /* rsi = &x[j] */
    movsd   (%rdi, %rcx, 8), %xmm1  /* A[i*n + j] */
    movsd   (%rsi), %xmm2            /* x[j] */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    incq    %rcx
    jmp     s1_inner

s1_store:
    movq    %rax, %rdi
    movq    -8(%rbp), %rsi     /* rsi = tmp */
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     s1_outer

s1_done:
    /*
     * Step 2: y = A^T * tmp
     * For j in 0..n-1:
     *   acc = 0
     *   for i in 0..m-1:
     *     acc += A[i*n + j] * tmp[i]
     *   y[j] = acc
     */
    xorq    %rax, %rax      /* rax = j = 0 */
    
s2_outer:
    cmpq    %r13, %rax
    jge     s2_done
    /* rax = j, r13 = n, r12 = m, r14 = A */
    
    xorpd   %xmm0, %xmm0    /* acc = 0 */
    xorq    %rcx, %rcx      /* rcx = i = 0 */
    
    movq    -8(%rbp), %rsi  /* rsi = tmp */
    
s2_inner:
    cmpq    %r12, %rcx
    jge     s2_store
    /* rcx = i, rax = j, r14 = A, rsi = tmp */
    
    /* index = i*n + j = rcx * r13 + rax */
    movq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rax, %rdi
    addq    %r14, %rdi      /* rdi = &A[i*n + j] */
    
    movsd   (%rdi), %xmm1
    movq    %rcx, %rdx
    leaq    (%rsi, %rdx, 8), %rdx   /* rdx = &tmp[i] */
    movsd   (%rdx), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    incq    %rcx
    jmp     s2_inner

s2_store:
    leaq    (%r15, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     s2_outer

s2_done:
    leave
    ret

    .size atax, .-atax
