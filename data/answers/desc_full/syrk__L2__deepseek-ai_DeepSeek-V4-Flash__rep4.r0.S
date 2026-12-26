/* syrk.S - implementation of syrk */
  
    .text
    .globl syrk
    .type syrk, @function

/* 
   void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
   rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
   Lower triangle update: C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C[i][j]  for j<=i
*/
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save inputs in callee-saved regs */
    movq %rdi, %r12   /* n */
    movq %rsi, %r13   /* m */
    movsd %xmm0, %xmm14 /* alpha */
    movsd %xmm1, %xmm15 /* beta */
    movq %rdx, %r14   /* C */
    movq %rcx, %r15   /* A */

    /* if alpha == 0, we can just scale C by beta */
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm14
    jne .Lalpha_nonzero
    /* alpha == 0 case */
    /* C = beta * C (only lower triangle, but since beta*C has no dependency on upper, we just do all elements but keep upper unchanged) */
    xorl %r8d, %r8d   /* i */
.L_zero_alpha_i:
    cmpq %r12, %r8
    jge .Lzero_done
    movq %r8, %r9     /* j */
.L_zero_alpha_j:
    cmpq %r8, %r9
    jg .Lzero_alpha_next_i
    /* C[i][j] *= beta */
    movq %r14, %rax
    imulq %r12, %r8
    addq %r9, %r8
    movsd (%r14,%r8,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r14,%r8,8)
    /* restore r8 for next loop */
    movq %r8, %rax
    movq %r12, %rcx
    xorq %rdx, %rdx
    divq %rcx
    movq %rax, %r8
    /* simpler: we will just loop with i and j using separate counters */
    incq %r9
    jmp .L_zero_alpha_j
.L_zero_alpha_next_i:
    incq %r8
    jmp .L_zero_alpha_i
.Lzero_done:
    jmp .Lend

.Lalpha_nonzero:

    /* Main computation: C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C[i][j], j<=i */
    xorl %r8d, %r8d   /* i = 0 */
.Louter_i:
    cmpq %r12, %r8
    jge .Ldone
    /* j = 0 */
    xorl %r9d, %r9d
.Linner_j:
    cmpq %r8, %r9
    jg .Lnext_i    /* only j <= i */
    
    /* Compute dot product sum = sum_k A[i][k] * A[j][k] */
    xorl %r10d, %r10d   /* k = 0 */
    xorpd %xmm2, %xmm2  /* accumulator sum */
.Lloop_k:
    cmpq %r13, %r10
    jge .Lend_k
    /* A[i][k] at index i*m + k */
    movq %r15, %rax
    imulq %r13, %r8
    addq %r10, %r8
    movsd (%r15,%r8,8), %xmm3   /* A[i][k] */
    /* A[j][k] at index j*m + k */
    movq %r15, %rcx
    imulq %r13, %r9
    addq %r10, %r9
    movsd (%r15,%r9,8), %xmm4   /* A[j][k] */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    /* restore i and j registers for next k */
    movq %r8, %rax
    subq %r10, %rax
    xorq %rdx, %rdx
    divq %r13
    movq %rax, %r8
    movq %r9, %rcx
    subq %r10, %rcx
    xorq %rdx, %rdx
    divq %r13
    movq %rcx, %r9
    incq %r10
    jmp .Lloop_k
.Lend_k:
    /* sum is in xmm2 */
    /* alpha * sum */
    mulsd %xmm14, %xmm2
    /* C[i][j] * beta */
    movq %r14, %rax
    imulq %r12, %r8
    addq %r9, %r8
    movsd (%r14,%r8,8), %xmm3
    mulsd %xmm15, %xmm3
    /* add */
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r14,%r8,8)

    /* restore i and j after using them in indexing */
    movq %r8, %rax
    xorq %rdx, %rdx
    divq %r12
    movq %rax, %r8
    movq %r9, %rcx
    xorq %rdx, %rdx
    divq %r12
    movq %rcx, %r9

    incq %r9
    jmp .Linner_j
.Lnext_i:
    incq %r8
    jmp .Louter_i

.Ldone:
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size syrk, .-syrk
