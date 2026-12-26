/* gemm.S - C = alpha * A * B + beta * C */
    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Register usage:
       rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
       rcx = C, r8 = A, r9 = B
       Later: r10 = loop counters, r11 = pointers, etc. */

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move alpha and beta from xmm0/xmm1 to xmm8/xmm9 for preservation */
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9

    /* Because we use AVX, we can multiply vectors by scalars, but for
       simplicity we'll handle each element with scalar double ops in loops.
       For high performance we could unroll, but here we produce a correct,
       portable version. */

    /* Quick check: if ni==0 or nj==0 or nk==0, just return */
    testq   %rdi, %rdi
    jz      .Ldone
    testq   %rsi, %rsi
    jz      .Ldone
    testq   %rdx, %rdx
    jz      .Ldone

    /* We'll implement three nested loops with i, j, k ordering:
       for (i=0; i<ni; i++)
         for (j=0; j<nj; j++)
           acc = 0
           for (k=0; k<nk; k++)
              acc += A[i*nk+k] * B[k*nj+j]
           C[i*nj+j] = alpha*acc + beta*C[i*nj+j]
    */

    /* loop counters: r10=i, r11=j, r12=k */
    xorl    %r10d, %r10d              /* i = 0 */
.Li_loop:
    cmpq    %rdi, %r10                /* if i >= ni, done */
    jge     .Ldone

    xorl    %r11d, %r11d              /* j = 0 */
.Lj_loop:
    cmpq    %rsi, %r11                /* if j >= nj, next i */
    jge     .Lnext_i

    /* compute offset for C: i*nj + j */
    movq    %r10, %rax
    imulq   %rsi, %rax                /* rax = i*nj */
    addq    %r11, %rax                /* rax = i*nj+j */
    leaq    (%rcx,%rax,8), %r13       /* r13 = &C[i][j] */

    /* accumulator in %xmm7 = 0 */
    vxorpd  %xmm7, %xmm7, %xmm7

    xorl    %r12d, %r12d              /* k=0 */
.Lk_loop:
    cmpq    %rdx, %r12                /* if k >= nk, finish dot product */
    jge     .Lend_k

    /* compute A[i][k] : offset in A = i*nk + k */
    movq    %r10, %rax
    imulq   %rdx, %rax                /* rax = i*nk */
    addq    %r12, %rax                /* rax = i*nk+k */
    leaq    (%r8,%rax,8), %r14        /* r14 = &A[i][k] */

    /* compute B[k][j] : offset in B = k*nj + j */
    movq    %r12, %rax
    imulq   %rsi, %rax                /* rax = k*nj */
    addq    %r11, %rax                /* rax = k*nj+j */
    leaq    (%r9,%rax,8), %r15        /* r15 = &B[k][j] */

    /* load and multiply-add */
    vmovsd  (%r14), %xmm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0       /* xmm0 = A[i][k]*B[k][j] */
    vaddsd  %xmm0, %xmm7, %xmm7       /* acc += product */

    incq    %r12
    jmp     .Lk_loop

.Lend_k:
    /* C = alpha * acc + beta * C */
    vmovsd  (%r13), %xmm0             /* load old C[i][j] */
    vmovsd  %xmm0, %xmm6              /* save old for beta multiplication */
    vmulsd  %xmm7, %xmm8, %xmm0       /* alpha * acc */
    vmulsd  %xmm6, %xmm9, %xmm1       /* beta * oldC */
    vaddsd  %xmm1, %xmm0, %xmm0       /* alpha*acc + beta*oldC */
    vmovsd  %xmm0, (%r13)             /* store result */

    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
