    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve dimensions and compute row strides. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    leaq    (,%rsi,8), %r15         /* nj * 8: B/C row stride */
    leaq    (,%rdx,8), %rbx         /* nk * 8: A row stride */

    movq    %r9, %rbp               /* original B base */
    movq    %r13, %rsi
    andq    $-4, %rsi               /* V = nj rounded down to multiple of 4 */

    vbroadcastsd %xmm1, %ymm1       /* beta in all four lanes */
    xorl    %edi, %edi              /* i = 0 */

.Lrow_loop:
    /* Scale the current C row by beta. */
    xorl    %r11d, %r11d            /* j = 0 */
    testq   %rsi, %rsi
    je      .Lscale_tail

.Lscale_vector:
    vmovupd (%rcx,%r11,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r11,8)
    addq    $4, %r11
    cmpq    %rsi, %r11
    jb      .Lscale_vector

.Lscale_tail:
    cmpq    %r13, %r11
    jae     .Laccumulate_init
    vmovsd  (%rcx,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lscale_tail

.Laccumulate_init:
    movq    %rbp, %r9               /* B row k */
    movq    %r8, %rdx               /* &A[i,0] */
    xorl    %r10d, %r10d            /* k = 0 */

.Lk_loop:
    /* a = alpha * A[i,k], then broadcast a. */
    vmulsd  (%rdx), %xmm0, %xmm2
    addq    $8, %rdx
    vbroadcastsd %xmm2, %ymm2

    xorl    %r11d, %r11d            /* j = 0 */
    testq   %rsi, %rsi
    je      .Laccumulate_tail

.Laccumulate_vector:
    vmovupd (%r9,%r11,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%r11,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    addq    $4, %r11
    cmpq    %rsi, %r11
    jb      .Laccumulate_vector

.Laccumulate_tail:
    cmpq    %r13, %r11
    jae     .Lnext_k
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%r11,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    incq    %r11
    jmp     .Laccumulate_tail

.Lnext_k:
    addq    %r15, %r9               /* next B row */
    incq    %r10
    cmpq    %r14, %r10
    jb      .Lk_loop

    addq    %rbx, %r8               /* next A row */
    addq    %r15, %rcx              /* next C row */
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
