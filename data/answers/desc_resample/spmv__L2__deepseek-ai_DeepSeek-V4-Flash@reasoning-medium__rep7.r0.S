/* spmv.s - Sparse matrix-vector multiplication (CSR format) using AVX2 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbp          /* nrows */
    movq    %rdx, %r12          /* rowptr */
    movq    %rcx, %r13          /* col */
    movq    %r8,  %r14          /* val */
    movq    %r9,  %r15          /* x */
    movq    56(%rsp), %rbx      /* y (on stack) */

    xorl    %edi, %edi          /* i = 0 (row index) */

.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Ldone

    /* Get start = rowptr[i] and end = rowptr[i+1] */
    movq    (%r12,%rdi,8), %rax     /* start */
    movq    8(%r12,%rdi,8), %rcx    /* end */

    /* Check for empty row */
    cmpq    %rcx, %rax
    je      .Lempty_row

    /* Initialize accumulator to 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* j = start */
    movq    %rax, %rsi
    /* count = end - start */
    movq    %rcx, %rdx
    subq    %rax, %rdx

    /* If count >= 4, use vectorized loop */
    cmpq    $4, %rdx
    jl      .Lscalar

.Lvector_loop:
    /* Load 4 column indices into ymm2 */
    vmovdqu (%r13,%rsi,8), %ymm2
    /* Load 4 values from val[] */
    vmovupd (%r14,%rsi,8), %ymm3

    /* Set mask register to all ones (for gather) */
    vpcmpeqd %ymm1, %ymm1, %ymm1

    /* Gather x[col[j]] ... x[col[j+3]] */
    vgatherqpd %ymm1, (%r15,%ymm2,8), %ymm1

    /* val[j] * x[col[j]] */
    vmulpd  %ymm3, %ymm1, %ymm1
    /* accumulate */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Lvector_loop

.Lscalar:
    /* Handle remaining elements (0..3) */
    testq   %rdx, %rdx
    jz      .Lvector_done

.Lscalar_loop:
    /* Load col[j] */
    movq    (%r13,%rsi,8), %rcx
    /* Load val[j] */
    vmovsd  (%r14,%rsi,8), %xmm1
    /* Compute val[j] * x[col[j]] */
    vmulsd  (%r15,%rcx,8), %xmm1, %xmm1
    /* Add to accumulator */
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rsi
    decq    %rdx
    jnz     .Lscalar_loop

.Lvector_done:
    /* Reduce 4 doubles in ymm0 to one scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store y[i] */
    vmovsd  %xmm0, (%rbx,%rdi,8)
    jmp     .Lnext_row

.Lempty_row:
    /* Store 0.0 for empty row */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spmv, .-spmv
