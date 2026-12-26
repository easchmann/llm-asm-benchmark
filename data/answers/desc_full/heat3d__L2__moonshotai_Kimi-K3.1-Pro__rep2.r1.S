    .text
    .globl heat3d
    .type heat3d, @function

    /*
     * Register usage:
     *   r15 = remaining time steps
     *   r14 = n
     *   r12 = source array base for the current pass
     *   r13 = destination array base for the current pass
     *   rbx = 8*n       (row stride)
     *   rbp = 8*n*n     (plane stride)
     *   r10 = -8*n*n
     *   r11 = -8*n
     *
     * Each pass evaluates the stencil as
     *   0.25 * center + 0.125 * (sum of the six neighbors),
     * which is algebraically A + 0.125*(D_i A + D_j A + D_k A).
     * Source and destination are exchanged after each pass, so two
     * passes implement one complete time step.
     */
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r12
    movq    %rcx, %r13

    leaq    0(,%r14,8), %rbx
    movq    %rbx, %rbp
    imulq   %r14, %rbp

    movq    %rbp, %r10
    negq    %r10
    movq    %rbx, %r11
    negq    %r11

    vbroadcastsd .Lheat3d_quarter(%rip), %ymm4
    vbroadcastsd .Lheat3d_eighth(%rip), %ymm5

.Lheat3d_time_loop:
    movl    $2, %eax                    /* two passes per time step */

.Lheat3d_pass_loop:
    /* Start both pointers at interior element (1,1,1). */
    leaq    8(%r12,%rbp), %rsi
    addq    %rbx, %rsi
    leaq    8(%r13,%rbp), %rdi
    addq    %rbx, %rdi

    movq    %r14, %r8
    subq    $2, %r8                     /* n-2 interior i values */

.Lheat3d_i_loop:
    movq    %r14, %r9
    subq    $2, %r9                     /* n-2 interior j values */

.Lheat3d_j_loop:
    movq    %r14, %rcx
    subq    $2, %rcx                    /* interior k values remaining */

.Lheat3d_vector_loop:
    cmpq    $4, %rcx
    jl      .Lheat3d_scalar_loop

    vmovupd (%rsi), %ymm0               /* center */
    vmovupd (%rsi,%r10,1), %ymm1        /* i-1 */
    vaddpd  (%rsi,%rbp,1), %ymm1, %ymm1 /* i+1 */
    vaddpd  (%rsi,%r11,1), %ymm1, %ymm1 /* j-1 */
    vaddpd  (%rsi,%rbx,1), %ymm1, %ymm1 /* j+1 */
    vaddpd  -8(%rsi), %ymm1, %ymm1      /* k-1 */
    vaddpd  8(%rsi), %ymm1, %ymm1       /* k+1 */

    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lheat3d_vector_loop

.Lheat3d_scalar_loop:
    testq   %rcx, %rcx
    jz      .Lheat3d_row_done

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
    jmp     .Lheat3d_scalar_loop

.Lheat3d_row_done:
    /*
     * The pointers currently denote k=n-1.  Advancing two elements
     * reaches (i,j+1,1), including after the last interior row.
     */
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %r9
    jnz     .Lheat3d_j_loop

    /* Advance from (i,n-1,1) to (i+1,1,1). */
    leaq    (%rsi,%rbx,2), %rsi
    leaq    (%rdi,%rbx,2), %rdi
    decq    %r8
    jnz     .Lheat3d_i_loop

    xchgq   %r12, %r13                  /* exchange source and destination */
    decl    %eax
    jnz     .Lheat3d_pass_loop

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
