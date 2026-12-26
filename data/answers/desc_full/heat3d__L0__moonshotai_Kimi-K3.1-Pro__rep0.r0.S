    .section .rodata
    .p2align 3
.LC_eighth:
    .double 0.125

    .text

/*
 * Compute one complete interior stencil pass.
 *
 * Fixed registers:
 *   rbx = n*n*8                  (plane stride in bytes)
 *   rbp = n*8                    (row stride in bytes)
 *   r8  = -n*n*8
 *   r9  = -n*8
 *   r12 = n-2                    (interior extent)
 *   ymm15/xmm15 = 0.125
 *
 * The source and destination arguments are register names without '%'.
 */
    .macro STENCIL_PASS src, dst
    leaq    (%\src,%rbx), %r10
    leaq    8(%r10,%rbp), %r10       /* source (1,1,1) */
    leaq    (%\dst,%rbx), %r11
    leaq    8(%r11,%rbp), %r11       /* destination (1,1,1) */

    movq    %r12, %rdi               /* remaining i values */
.Lsp_i\@:
    movq    %r12, %rsi               /* remaining j values */
.Lsp_j\@:
    xorl    %edx, %edx               /* byte offset from k=1 */
    movq    %r12, %rcx               /* remaining k values */

.Lsp_vector_test\@:
    cmpq    $4, %rcx
    jb      .Lsp_tail_test\@

    leaq    (%r10,%rdx), %rax        /* current source center */
    vmovupd (%rax), %ymm0            /* center */
    vaddpd  %ymm0, %ymm0, %ymm7      /* 2.0 * center */

    /* i-direction contribution */
    vmovupd (%rax,%rbx), %ymm1       /* (i+1,j,k) */
    vsubpd  %ymm7, %ymm1, %ymm1
    vmovupd (%rax,%r8), %ymm2        /* (i-1,j,k) */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1

    /* j-direction contribution, accumulated with the i contribution */
    vmovupd (%rax,%rbp), %ymm2       /* (i,j+1,k) */
    vsubpd  %ymm7, %ymm2, %ymm2
    vmovupd (%rax,%r9), %ymm3        /* (i,j-1,k) */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-direction contribution, then add the center value */
    vmovupd 8(%rax), %ymm2           /* (i,j,k+1) */
    vsubpd  %ymm7, %ymm2, %ymm2
    vmovupd -8(%rax), %ymm3          /* (i,j,k-1) */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11,%rdx)

    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lsp_vector_test\@

.Lsp_tail_test\@:
    testq   %rcx, %rcx
    jz      .Lsp_row_done\@

.Lsp_scalar\@:
    leaq    (%r10,%rdx), %rax
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm7

    vmovsd  (%rax,%rbx), %xmm1
    vsubsd  %xmm7, %xmm1, %xmm1
    vmovsd  (%rax,%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1

    vmovsd  (%rax,%rbp), %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2
    vmovsd  (%rax,%r9), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmovsd  8(%rax), %xmm2
    vsubsd  %xmm7, %xmm2, %xmm2
    vmovsd  -8(%rax), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r11,%rdx)

    addq    $8, %rdx
    decq    %rcx
    jne     .Lsp_scalar\@

.Lsp_row_done\@:
    addq    %rbp, %r10               /* next j */
    addq    %rbp, %r11
    decq    %rsi
    jne     .Lsp_j\@

    /*
     * The j loop advanced by (n-2) rows.  Adding two more row strides
     * advances the pointers by exactly one plane relative to the old
     * (i,1,1) position, producing (i+1,1,1).
     */
    leaq    (%r10,%rbp,2), %r10
    leaq    (%r11,%rbp,2), %r11
    decq    %rdi
    jne     .Lsp_i\@
    .endm

    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13               /* time steps remaining */
    movq    %rdx, %r14               /* A */
    movq    %rcx, %r15               /* B */
    leaq    -2(%rsi), %r12           /* interior extent n-2 */

    leaq    0(,%rsi,8), %rbp         /* row stride: n*8 */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    leaq    0(,%rax,8), %rbx         /* plane stride: n*n*8 */

    movq    %rbx, %r8
    negq    %r8                      /* negative plane stride */
    movq    %rbp, %r9
    negq    %r9                      /* negative row stride */

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lheat_time_loop:
    STENCIL_PASS r14, r15             /* A -> B */
    STENCIL_PASS r15, r14             /* B -> A */

    decq    %r13
    jne     .Lheat_time_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
