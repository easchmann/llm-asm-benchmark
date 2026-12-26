    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* m */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */

    leaq    0(,%r12,8), %rbx        /* A row stride: 8*m */
    leaq    0(,%r13,8), %rbp        /* B row stride: 8*n */

    /* Replicate alpha into all four lanes of YMM0. */
    vunpcklpd %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    movq    %r15, %r9               /* Address of B(i,0), initially i = 0 */
    movq    %r14, %rsi
    addq    %rbx, %rsi              /* Address of A(i+1,i), initially A(1,0) */

    movq    %r12, %rcx
    decq    %rcx                    /* Inner trip count: m-i-1 */

    movq    %r13, %r11
    andq    $-4, %r11               /* n rounded down to a multiple of four */
    xorl    %edi, %edi              /* i = 0 */

.Lrow_loop:
    xorl    %r8d, %r8d              /* j = 0 */
    testq   %r11, %r11
    je      .Lscalar_test

.Lvector_loop:
    vmovupd (%r9,%r8,8), %ymm1      /* B(i,j..j+3) */

    movq    %rsi, %rdx              /* A(k,i), initially k = i+1 */
    movq    %rcx, %rax
    testq   %rax, %rax
    je      .Lvector_scale

    leaq    (%r9,%r8,8), %r10
    addq    %rbp, %r10              /* B(k,j), initially k = i+1 */

.Lvector_inner:
    vbroadcastsd (%rdx), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    %rbx, %rdx              /* Next row of A */
    addq    %rbp, %r10              /* Next row of B */
    decq    %rax
    jne     .Lvector_inner

.Lvector_scale:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%r8,8)

    addq    $4, %r8
    cmpq    %r11, %r8
    jb      .Lvector_loop

.Lscalar_test:
    cmpq    %r13, %r8
    jae     .Lrow_done

.Lscalar_loop:
    vmovsd  (%r9,%r8,8), %xmm1      /* B(i,j) */

    movq    %rsi, %rdx
    movq    %rcx, %rax
    testq   %rax, %rax
    je      .Lscalar_scale

    leaq    (%r9,%r8,8), %r10
    addq    %rbp, %r10              /* B(i+1,j) */

.Lscalar_inner:
    vmovsd  (%r10), %xmm3
    vmulsd  (%rdx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    addq    %rbx, %rdx
    addq    %rbp, %r10
    decq    %rax
    jne     .Lscalar_inner

.Lscalar_scale:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%r8,8)

    incq    %r8
    cmpq    %r13, %r8
    jb      .Lscalar_loop

.Lrow_done:
    addq    %rbp, %r9               /* Next output row of B */
    addq    %rbx, %rsi
    addq    $8, %rsi                /* A(i+1,i) -> A(i+2,i+1) */
    decq    %rcx
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
