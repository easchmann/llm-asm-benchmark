    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the runtime sizes and form row strides in bytes. */
    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* n */
    leaq    0(,%r12,8), %rbx        /* A row stride: 8*m */
    leaq    0(,%r13,8), %rbp        /* B row stride: 8*n */

    leaq    (%rdx,%rbx), %r14       /* would-be A[i+1][i], initially i = 0 */
    movq    %rcx, %r15              /* current B output row */
    movq    %r12, %r10              /* rows remaining */

    /* Replicate alpha to all four lanes without a memory access. */
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

.Lrow_loop:
    movq    %r15, %r8               /* current output element address */
    movq    %r13, %r9               /* columns remaining in this row */

.Lvector_test:
    cmpq    $4, %r9
    jb      .Lscalar_test

    vmovupd (%r8), %ymm2            /* accumulator = original B[i][j..j+3] */
    movq    %r14, %rdi              /* &A[i+1][i] */
    leaq    (%r8,%rbp), %rsi        /* &B[i+1][j] */
    leaq    -1(%r10), %rdx          /* m-i-1 contributions */
    testq   %rdx, %rdx
    jz      .Lvector_k_done

.Lvector_k_loop:
    vbroadcastsd (%rdi), %ymm1      /* A[k][i] */
    vmovupd (%rsi), %ymm3           /* B[k][j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    %rbx, %rdi
    addq    %rbp, %rsi
    decq    %rdx
    jnz     .Lvector_k_loop

.Lvector_k_done:
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)

    addq    $32, %r8
    subq    $4, %r9
    jmp     .Lvector_test

.Lscalar_test:
    testq   %r9, %r9
    jz      .Lrow_done

.Lscalar_loop:
    vmovsd  (%r8), %xmm2            /* accumulator = original B[i][j] */
    movq    %r14, %rdi              /* &A[i+1][i] */
    leaq    (%r8,%rbp), %rsi        /* &B[i+1][j] */
    leaq    -1(%r10), %rdx
    testq   %rdx, %rdx
    jz      .Lscalar_k_done

.Lscalar_k_loop:
    vmovsd  (%rdi), %xmm1           /* A[k][i] */
    vmovsd  (%rsi), %xmm3           /* B[k][j] */
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    %rbx, %rdi
    addq    %rbp, %rsi
    decq    %rdx
    jnz     .Lscalar_k_loop

.Lscalar_k_done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)

    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_loop

.Lrow_done:
    addq    %rbp, %r15              /* next B row */
    leaq    8(%r14,%rbx), %r14      /* next would-be A[i+1][i] */
    decq    %r10
    jnz     .Lrow_loop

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
