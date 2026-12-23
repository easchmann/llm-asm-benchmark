    .text
    .globl heat3d
    .type heat3d, @function

    /*
     * Compute one complete interior pass from \src to \dst.
     *
     * %rsi and %rdi point at corresponding source and destination elements.
     * %rbp = 8*n*n, %rbx = 8*n, %r10 = -8*n*n, %r11 = -8*n.
     *
     * The stencil is evaluated as
     *     0.25 * center + 0.125 * (sum of the six neighbors),
     * which is algebraically A + 0.125 * (D_i A + D_j A + D_k A).
     */
    .macro STENCIL_PASS src, dst
    leaq    8(\src,\rbp), %rsi
    addq    %rbx, %rsi                  /* source (1,1,1) */
    leaq    8(\dst,\rbp), %rdi
    addq    %rbx, %rdi                  /* destination (1,1,1) */

    movq    %r14, %r8
    subq    $2, %r8                     /* n-2 i values */
.Lheat3d_i_\@:
    movq    %r14, %r9
    subq    $2, %r9                     /* n-2 j values */

.Lheat3d_j_\@:
    movq    %r14, %rcx
    subq    $2, %rcx                    /* n-2 k values remaining */

.Lheat3d_vector_\@:
    cmpq    $4, %rcx
    jl      .Lheat3d_scalar_\@

    vmovupd (%rsi), %ymm0               /* center */
    vmovupd (%rsi,%r10,1), %ymm1        /* i-1 */
    vaddpd  (%rsi,%rbp,1), %ymm1, %ymm1 /* i+1 */
    vaddpd  (%rsi,%r11,1), %ymm1, %ymm1 /* j-1 */
    vaddpd  (%rsi,%rbx,1), %ymm1, %ymm1 /* j+1 */
    vaddpd  -8(%rsi), %ymm1, %ymm1      /* k-1 */
    vaddpd  8(%rsi), %ymm1, %ymm1       /* k+1 */

    vmulpd  %ymm4, %ymm0, %ymm0         /* 0.25 * center */
    vmulpd  %ymm5, %ymm1, %ymm1         /* 0.125 * neighbor sum */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lheat3d_vector_\@

.Lheat3d_scalar_\@:
    testq   %rcx, %rcx
    jz      .Lheat3d_row_done_\@

    vmovsd  (%rsi), %xmm0
    vmovsd  (%rsi,%r10,1), %xmm1
    vaddsd  (%rsi,%rbp,1), %xmm1, %xmm1
    vaddsd  (%rsi,%r11,1), %xmm1, %xmm1
    vaddsd  (%rsi,%rbx,1), %xmm1, %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1

    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lheat3d_scalar_\@

.Lheat3d_row_done_\@:
    /*
     * The pointers are at k=n-1. Advancing two elements reaches
     * (i,j+1,1), including when j was the last interior row.
     */
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %r9
    jnz     .Lheat3d_j_\@

    /* Advance from (i,n-1,1) to (i+1,1,1). */
    leaq    (%rsi,%rbx,2), %rsi
    leaq    (%rdi,%rbx,2), %rdi
    decq    %r8
    jnz     .Lheat3d_i_\@
    .endm

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15                  /* remaining time steps */
    movq    %rsi, %r14                  /* n */
    movq    %rdx, %r12                  /* A */
    movq    %rcx, %r13                  /* B */

    leaq    0(,%r14,8), %rbx            /* row stride: 8*n */
    movq    %rbx, %rbp
    imulq   %r14, %rbp                  /* plane stride: 8*n*n */

    movq    %rbp, %r10
    negq    %r10                        /* -plane stride */
    movq    %rbx, %r11
    negq    %r11                        /* -row stride */

    vbroadcastsd .Lheat3d_quarter(%rip), %ymm4
    vbroadcastsd .Lheat3d_eighth(%rip), %ymm5

.Lheat3d_time_loop:
    STENCIL_PASS %r12, %r13             /* A -> B */
    STENCIL_PASS %r13, %r12             /* B -> A */

    decq    %r15
    jnz     .Lheat3d_time_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .p2align 3
.Lheat3d_quarter:
    .double 0.25
.Lheat3d_eighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
