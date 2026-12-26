    .text
    .globl atax
    .type atax, @function
atax:
    /* SysV args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      /* rbx = m */
    movq    %rsi, %rbp      /* rbp = n */
    movq    %rdx, %r12      /* r12 = A */
    movq    %rcx, %r13      /* r13 = x */
    movq    %r8,  %r14      /* r14 = y */
    movq    %r9,  %r15      /* r15 = tmp */

    movq    %rbp, %r10
    shlq    $3, %r10        /* r10 = n*8  (row stride in bytes) */

    /* ---------------------------------------------------------------
       Phase 1: tmp[i] = sum_j A[i][j] * x[j]   for i = 0 .. m-1
       --------------------------------------------------------------- */
    movq    %r12, %rcx      /* rcx = &A[i][0] (running) */
    movq    %r15, %rdi      /* rdi = &tmp[i] (running) */
    movq    %rbx, %rax      /* i counter = m */

phase1_outer:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rcx, %rsi      /* rsi = walking row ptr */
    movq    %r13, %r8       /* r8  = walking x ptr   */
    movq    %rbp, %r9       /* j counter = n */

phase1_inner:
    vmovsd  (%rsi), %xmm1   /* A[i][j] */
    vmovsd  (%r8),  %xmm2   /* x[j]    */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %r8
    decq    %r9
    jnz     phase1_inner

    vmovsd  %xmm0, (%rdi)   /* tmp[i] = sum */
    addq    $8,   %rdi
    addq    %r10, %rcx      /* next row */
    decq    %rax
    jnz     phase1_outer

    /* ---------------------------------------------------------------
       Phase 2: y[j] = sum_i A[i][j] * tmp[i]   for j = 0 .. n-1
       --------------------------------------------------------------- */
    movq    %r12, %rcx      /* rcx = &A[0][j] (running, col base) */
    movq    %r14, %rdi      /* rdi = &y[j]    (running) */
    movq    %rbp, %rax      /* j counter = n */

phase2_outer:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rcx, %rsi      /* rsi = walking column ptr */
    movq    %r15, %r8       /* r8  = walking tmp ptr    */
    movq    %rbx, %r9       /* i counter = m */

phase2_inner:
    vmovsd  (%rsi), %xmm1   /* A[i][j] */
    vmovsd  (%r8),  %xmm2   /* tmp[i]  */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r10, %rsi      /* next row (stride n*8) */
    addq    $8,   %r8       /* next tmp */
    decq    %r9
    jnz     phase2_inner

    vmovsd  %xmm0, (%rdi)   /* y[j] = sum */
    addq    $8, %rdi        /* next y */
    addq    $8, %rcx        /* next column */
    decq    %rax
    jnz     phase2_outer

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
