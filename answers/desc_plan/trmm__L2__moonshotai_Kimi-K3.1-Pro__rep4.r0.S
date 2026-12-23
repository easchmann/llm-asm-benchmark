    .text
    .globl trmm
    .type trmm, @function
    .p2align 4
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments and precompute strides and the vector column limit. */
    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */
    leaq    (,%r12,8), %rbp         /* A row stride: 8*m */
    leaq    (,%r13,8), %rdi         /* B row stride: 8*n */
    movq    %r13, %rsi
    andq    $-4, %rsi               /* n4 = n rounded down to a multiple of 4 */

    vbroadcastsd %xmm0, %ymm1       /* Four copies of alpha */
    movq    %r15, %r10              /* Current B row: B[i,0] */
    xorl    %ebx, %ebx              /* i = 0 */

.Louter_loop:
    /* Number of contributing rows: k = i+1, ..., m-1. */
    movq    %r12, %r11
    subq    %rbx, %r11
    decq    %r11
    jz      .Lscale_row

    /* r8 = &A[i+1,i], r9 = &B[i+1,0]. */
    leaq    1(%rbx), %rcx
    imulq   %rbp, %rcx
    leaq    (%r14,%rcx), %r8
    leaq    (%r8,%rbx,8), %r8
    leaq    (%r10,%rdi), %r9

.Lk_loop:
    vbroadcastsd (%r8), %ymm2       /* A[k,i] */
    xorl    %eax, %eax              /* j = 0 */

.Laccum_vector_test:
    cmpq    %rsi, %rax
    jae     .Laccum_scalar_test

    vmovupd (%r10,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax,8)

    addq    $4, %rax
    jmp     .Laccum_vector_test

.Laccum_scalar_test:
    cmpq    %r13, %rax
    jae     .Lnext_k

    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax,8)

    incq    %rax
    jmp     .Laccum_scalar_test

.Lnext_k:
    addq    %rbp, %r8               /* Next A[k,i] */
    addq    %rdi, %r9               /* Next B[k,0] */
    decq    %r11
    jnz     .Lk_loop

.Lscale_row:
    xorl    %eax, %eax              /* j = 0 */

.Lscale_vector_test:
    cmpq    %rsi, %rax
    jae     .Lscale_scalar_test

    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax,8)

    addq    $4, %rax
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %r13, %rax
    jae     .Lrow_done

    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rax,8)

    incq    %rax
    jmp     .Lscale_scalar_test

.Lrow_done:
    incq    %rbx
    addq    %rdi, %r10
    cmpq    %r12, %rbx
    jb      .Louter_loop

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
