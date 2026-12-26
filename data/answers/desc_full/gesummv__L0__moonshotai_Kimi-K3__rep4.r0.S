    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4

gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Broadcast the scalar coefficients once (low double -> both lanes). */
    movapd  %xmm0, %xmm8
    unpcklpd %xmm8, %xmm8          /* xmm8 = [alpha, alpha] */
    movapd  %xmm1, %xmm9
    unpcklpd %xmm9, %xmm9          /* xmm9 = [beta, beta] */

    leaq    (,%rdi,8), %r10        /* r10 = row stride in bytes = 8*n */

    movq    %rdi, %rax
    andq    $-2, %rax              /* even row count */
    imulq   %r10, %rax             /* byte offset of A/B after the paired rows */
    movq    %rsi, %r11
    addq    %rax, %r11             /* end pointer for paired A rows */

    movq    %rsi, %rbx             /* A row i */
    leaq    (%rbx,%r10), %r15      /* A row i+1 */
    movq    %rdx, %r12             /* B row i */
    leaq    (%r12,%r10), %rbp      /* B row i+1 */
    movq    %rcx, %r13             /* &tmp[i] */
    movq    %r9,  %r14             /* &y[i] */

.Lgesummv_pair_outer:
    cmpq    %r11, %rbx
    jae     .Lgesummv_tail

    xorpd   %xmm2, %xmm2           /* [tmp_i, tmp_{i+1}] accumulators */
    xorpd   %xmm3, %xmm3           /* [y_i,  y_{i+1}]  accumulators */
    xorl    %eax, %eax             /* j = 0 */

.Lgesummv_pair_inner:
    movsd   (%r8,%rax,8), %xmm5
    unpcklpd %xmm5, %xmm5          /* [x_j, x_j] */

    movsd   (%rbx,%rax,8), %xmm4
    movhpd  (%r15,%rax,8), %xmm4   /* [A_i_j, A_{i+1}_j] */
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm2

    movsd   (%r12,%rax,8), %xmm6
    movhpd  (%rbp,%rax,8), %xmm6   /* [B_i_j, B_{i+1}_j] */
    mulpd   %xmm5, %xmm6
    addpd   %xmm6, %xmm3

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgesummv_pair_inner

    movups  %xmm2, (%r13)          /* tmp[i], tmp[i+1] */

    movapd  %xmm8, %xmm4
    mulpd   %xmm2, %xmm4           /* alpha * tmp accumulators */
    movapd  %xmm9, %xmm5
    mulpd   %xmm3, %xmm5           /* beta * y accumulators */
    addpd   %xmm5, %xmm4
    movups  %xmm4, (%r14)          /* y[i], y[i+1] */

    leaq    (%r10,%r10), %rax      /* advance by two rows */
    addq    %rax, %rbx
    addq    %rax, %r15
    addq    %rax, %r12
    addq    %rax, %rbp
    addq    $16, %r13
    addq    $16, %r14
    jmp     .Lgesummv_pair_outer

.Lgesummv_tail:
    testq   $1, %rdi
    jz      .Lgesummv_done

    xorpd   %xmm2, %xmm2           /* tmp accumulator */
    xorpd   %xmm3, %xmm3           /* y accumulator */
    xorl    %eax, %eax             /* j = 0 */

.Lgesummv_tail_inner:
    movsd   (%r8,%rax,8), %xmm5

    movsd   (%rbx,%rax,8), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r12,%rax,8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgesummv_tail_inner

    movsd   %xmm2, (%r13)          /* tmp[i] */

    movapd  %xmm8, %xmm4
    mulsd   %xmm2, %xmm4           /* alpha * tmp_i */
    movapd  %xmm9, %xmm5
    mulsd   %xmm3, %xmm5           /* beta * y_i */
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r14)          /* y[i] */

.Lgesummv_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
