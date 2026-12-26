    .text
    .globl trmm
    .type trmm, @function
trmm:
    /* Save the callee-saved registers used below. */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the arguments in fixed registers. */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A */
    movq    %rcx, %r15              /* r15 = B */

    movq    %rdi, %rbx
    shlq    $3, %rbx                /* rbx = 8*m, A row stride */
    movq    %rsi, %rbp
    shlq    $3, %rbp                /* rbp = 8*n, B row stride */

    vbroadcastsd %xmm0, %ymm0        /* alpha in all four lanes */

    movq    %r15, %r8               /* r8 = &B[i,0], initially i = 0 */
    leaq    (%r14,%rbx), %r9        /* r9 = &A[1,0] */
    xorl    %edi, %edi              /* i = 0 */

.Lrow_loop:
    /* t = m-i-1, the number of below-diagonal terms for this row. */
    movq    %r12, %rdx
    subq    %rdi, %rdx
    decq    %rdx

    xorl    %esi, %esi              /* j = 0 */

.Lvector_test:
    movq    %r13, %rax
    subq    %rsi, %rax              /* remaining columns = n-j */
    cmpq    $4, %rax
    jb      .Lscalar_test

    /* Process B[i,j..j+3]. */
    leaq    (%r8,%rsi,8), %rcx      /* destination address */
    vmovupd (%rcx), %ymm1           /* accumulator = initial B values */

    movq    %r9, %r10               /* walking pointer to A[k,i] */
    leaq    (%rcx,%rbp), %r11       /* walking pointer to B[k,j], k=i+1 */

    movq    %rdx, %rax
    testq   %rax, %rax
    jz      .Lvector_scale

.Lvector_k_loop:
    vbroadcastsd (%r10), %ymm2       /* A[k,i] in every lane */
    vmovupd (%r11), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    %rbx, %r10              /* advance to A[k+1,i] */
    addq    %rbp, %r11              /* advance to B[k+1,j] */
    decq    %rax
    jnz     .Lvector_k_loop

.Lvector_scale:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq    $4, %rsi
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %r13, %rsi
    jae     .Lrow_done

    /* Process one remaining column. */
    leaq    (%r8,%rsi,8), %rcx
    vmovsd  (%rcx), %xmm1

    movq    %r9, %r10
    leaq    (%rcx,%rbp), %r11

    movq    %rdx, %rax
    testq   %rax, %rax
    jz      .Lscalar_scale

.Lscalar_k_loop:
    vmovsd  (%r10), %xmm2
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    addq    %rbx, %r10
    addq    %rbp, %r11
    decq    %rax
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    incq    %rsi
    jmp     .Lscalar_test

.Lrow_done:
    incq    %rdi
    cmpq    %r12, %rdi
    jae     .Ldone

    addq    %rbp, %r8               /* next row of B */
    leaq    8(%r9,%rbx), %r9        /* advance A address by 8*(m+1) */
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

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
