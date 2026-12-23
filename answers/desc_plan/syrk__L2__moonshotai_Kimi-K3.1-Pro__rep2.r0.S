    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the arguments before reusing their incoming registers. */
    movq    %rdi, %r14              /* r14 = n */
    movq    %rsi, %r15              /* r15 = m */
    movq    %rdx, %r12              /* r12 = C */
    movq    %rcx, %r13              /* r13 = A */

    leaq    0(, %rsi, 8), %rdi      /* rdi = A row stride, 8*m */
    leaq    0(, %r14, 8), %rsi      /* rsi = C row stride, 8*n */

    movq    %r13, %r8               /* r8  = A row i */
    movq    %r12, %r9               /* r9  = C row i */
    xorl    %ebx, %ebx              /* i = 0 */

.Louter:
    movq    %r13, %r10              /* r10 = A row 0 */
    movq    %r9, %r11               /* r11 = &C(i,0) */
    xorl    %ebp, %ebp              /* j = 0 */

.Linner:
    movq    %r8, %rdx               /* Scan A row i. */
    movq    %r10, %rcx              /* Scan A row j. */
    movq    %r15, %rax              /* Elements remaining. */
    vxorpd  %ymm2, %ymm2, %ymm2     /* Vector dot-product accumulator. */

.Lvector_test:
    cmpq    $4, %rax
    jb      .Lreduce

    vmovupd (%rdx), %ymm3
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %rax
    jmp     .Lvector_test

.Lreduce:
    /* Reduce the four double lanes to one scalar in xmm2. */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    testq   %rax, %rax
    jz      .Ldot_done

.Lscalar_tail:
    vmovsd  (%rdx), %xmm3
    vmulsd  (%rcx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jnz     .Lscalar_tail

.Ldot_done:
    /* C(i,j) = alpha * dot + beta * C(i,j). */
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)

    addq    %rdi, %r10              /* Advance to A row j+1. */
    addq    $8, %r11                /* Advance to C(i,j+1). */
    incq    %rbp
    cmpq    %rbx, %rbp
    jle     .Linner                 /* Continue while j <= i. */

    addq    %rdi, %r8               /* Advance to A row i+1. */
    addq    %rsi, %r9               /* Advance to C row i+1. */
    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Louter

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
