/* call-id: 299530 */

.section .rodata
.align 8
.LC0: .double 0.125
.LC1: .double 0.25

.text

/*
 * Macro: PASS
 * Performs one heat3d pass:
 *   for i=1..n-2, j=1..n-2, k=1..n-2:
 *     dst[i][j][k] = 0.125*(src[i+1]+src[i-1]+src[i][j+1]+src[i][j-1]+src[i][j][k+1]+src[i][j][k-1])
 *                    + 0.25*src[i][j][k]
 *
 * Arguments (registers):
 *   \src - base address of source array (e.g., %r14 for A)
 *   \dst - base address of destination array (e.g., %r15 for B)
 *
 * Uses registers %r8..%r11, %rax, %rcx, %rdx, %rsi, %rdi and xmm0/xmm1/xmm8/xmm9.
 * Does not alter callee-saved registers (%rbx,%rbp,%r12..%r15) except through the
 * caller-provided \src and \dst, and does not preserve those either.
 */
.macro PASS src, dst
    movq    $1, %r8                 /* i = 1 */
.Li_\@:
    cmpq    %r9, %r8
    jg      .Li_end_\@

    movq    $1, %rcx                /* j = 1 */
.Lj_\@:
    cmpq    %r9, %rcx
    jg      .Lj_end_\@

    /* row_ptr_src = \src + i*stride_i + j*stride_j */
    movq    %r8, %rax
    imulq   %rbx, %rax              /* i*stride_i */
    addq    \src, %rax
    movq    %rcx, %rdx
    imulq   %rbp, %rdx              /* j*stride_j */
    addq    %rdx, %rax
    movq    %rax, %rsi              /* rsi = row_ptr_src */

    /* row_ptr_dst = \dst + i*stride_i + j*stride_j */
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    \dst, %rax
    movq    %rcx, %rdx
    imulq   %rbp, %rdx
    addq    %rdx, %rax
    movq    %rax, %rdi              /* rdi = row_ptr_dst */

    movq    $1, %r10                /* k = 1 */
.Lk_\@:
    cmpq    %r9, %r10
    jg      .Lk_end_\@

    movq    %r10, %r11
    shlq    $3, %r11                /* r11 = k*8 */

    /* load center a */
    movsd   (%rsi,%r11), %xmm0

    /* sum = 0 */
    xorpd   %xmm1, %xmm1

    /* up: src[i+1][j][k] */
    movq    %rsi, %rax
    addq    %r11, %rax
    addq    %rbx, %rax
    addsd   (%rax), %xmm1

    /* down: src[i-1][j][k] */
    movq    %rsi, %rax
    addq    %r11, %rax
    subq    %rbx, %rax
    addsd   (%rax), %xmm1

    /* front: src[i][j+1][k] */
    movq    %rsi, %rax
    addq    %r11, %rax
    addq    %rbp, %rax
    addsd   (%rax), %xmm1

    /* back: src[i][j-1][k] */
    movq    %rsi, %rax
    addq    %r11, %rax
    subq    %rbp, %rax
    addsd   (%rax), %xmm1

    /* left: src[i][j][k-1] */
    movq    %rsi, %rax
    addq    %r11, %rax
    subq    $8, %rax
    addsd   (%rax), %xmm1

    /* right: src[i][j][k+1] */
    movq    %rsi, %rax
    addq    %r11, %rax
    addq    $8, %rax
    addsd   (%rax), %xmm1

    /* result = 0.125*sum + 0.25*a */
    mulsd   .LC0(%rip), %xmm1       /* 0.125 * sum */
    mulsd   .LC1(%rip), %xmm0       /* 0.25 * a */
    addsd   %xmm0, %xmm1            /* result */

    movsd   %xmm1, (%rdi,%r11)

    incq    %r10
    jmp     .Lk_\@
.Lk_end_\@:
    incq    %rcx
    jmp     .Lj_\@
.Lj_end_\@:
    incq    %r8
    jmp     .Li_\@
.Li_end_\@:
.endm

.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved regs */
    movq    %rdi, %r12      /* tsteps */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %r14      /* A */
    movq    %rcx, %r15      /* B */

    /* stride_i = n*n*8 */
    movq    %r13, %rax
    imulq   %rax, %rax      /* n*n */
    shlq    $3, %rax        /* n*n*8 */
    movq    %rax, %rbx

    /* stride_j = n*8 */
    movq    %r13, %rax
    shlq    $3, %rax        /* n*8 */
    movq    %rax, %rbp

    /* n_minus_2 = n-2 */
    movq    %r13, %r9
    subq    $2, %r9

    /* Load constants for later */
    movsd   .LC0(%rip), %xmm8   /* 0.125 */
    movsd   .LC1(%rip), %xmm9   /* 0.25 */

.Ltstep_loop:
    testq   %r12, %r12
    jle     .Lend_loop

    /* Phase 1: B from A */
    PASS    %r14, %r15

    /* Phase 2: A from B */
    PASS    %r15, %r14

    decq    %r12
    jmp     .Ltstep_loop
.Lend_loop:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
.section .note.GNU-stack,"",@progbits
