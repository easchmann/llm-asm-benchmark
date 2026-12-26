/* call-id: 839629 */

    .text
    .globl heat3d
    .type heat3d, @function

.macro PASS SRCD, DSTD
    /* SRCD and DSTD are registers for source and destination pointers.
       n is in %rbx, n_bytes in %r14, n2_bytes in %r15. */

    /* i loop */
    movq $1, %r8               /* i = 1 */
    movq %rbx, %r9
    subq $1, %r9               /* r9 = n - 1 */

.Lloop_i_\@:
    cmp %r9, %r8
    jge .Lend_i_\@

    /* src_base_i = SRCD + i*n2_bytes */
    movq %r8, %rax
    imulq %r15, %rax
    addq \SRCD, %rax
    movq %rax, %rbp            /* rbp = src_base_i */

    /* j loop */
    movq $1, %r10              /* j = 1 */
.Lloop_j_\@:
    cmp %r9, %r10
    jge .Lend_j_\@

    /* src_base = src_base_i + j*n_bytes */
    movq %rbp, %rsi            /* rsi = src_base_i */
    movq %r10, %rax
    imulq %r14, %rax
    addq %rax, %rsi            /* rsi = src_base */

    /* dst_base = DSTD + (src_base - SRCD) */
    movq %rsi, %rax
    subq \SRCD, %rax
    addq \DSTD, %rax
    movq %rax, %rcx            /* rcx = dst_base */

    /* k loop */
    movq $1, %r11              /* k = 1 */
    movq %rbx, %rdx
    subq $2, %rdx              /* rdx = n - 2 */

.Lloop_k_\@:
    cmp %rdx, %r11
    jg .Lend_k_\@

    /* check if vector of 4 is possible: k+3 <= n-2 */
    movq %r11, %rax
    addq $3, %rax
    cmp %rdx, %rax
    jle .Lvector_\@

    /* scalar path */
    /* load center */
    movsd (%rsi,%r11,8), %xmm0

    /* up */
    movq %rsi, %rax
    subq %r15, %rax
    movsd (%rax,%r11,8), %xmm1
    /* down */
    movq %rsi, %rax
    addq %r15, %rax
    movsd (%rax,%r11,8), %xmm2
    /* left_j */
    movq %rsi, %rax
    subq %r14, %rax
    movsd (%rax,%r11,8), %xmm3
    /* right_j */
    movq %rsi, %rax
    addq %r14, %rax
    movsd (%rax,%r11,8), %xmm4
    /* left_k */
    leaq -8(%rsi,%r11,8), %rax
    movsd (%rax), %xmm5
    /* right_k */
    leaq 8(%rsi,%r11,8), %rax
    movsd (%rax), %xmm6

    /* sum = up+down + left_j+right_j + left_k+right_k */
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6        /* xmm6 = sum */

    /* 2*center + sum */
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm6

    /* multiply by 0.125 */
    mulsd .LC0(%rip), %xmm6

    /* store */
    movsd %xmm6, (%rcx,%r11,8)

    incq %r11
    jmp .Lloop_k_\@

.Lvector_\@:
    /* vector path (4 doubles) */
    vmovupd (%rsi,%r11,8), %ymm0        /* center */

    /* up */
    movq %rsi, %rax
    subq %r15, %rax
    vmovupd (%rax,%r11,8), %ymm1
    /* down */
    movq %rsi, %rax
    addq %r15, %rax
    vmovupd (%rax,%r11,8), %ymm2
    /* left_j */
    movq %rsi, %rax
    subq %r14, %rax
    vmovupd (%rax,%r11,8), %ymm3
    /* right_j */
    movq %rsi, %rax
    addq %r14, %rax
    vmovupd (%rax,%r11,8), %ymm4
    /* left_k */
    leaq -8(%rsi,%r11,8), %rax
    vmovupd (%rax), %ymm5
    /* right_k */
    leaq 8(%rsi,%r11,8), %rax
    vmovupd (%rax), %ymm6

    /* sum = up+down + left_j+right_j + left_k+right_k */
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7        /* ymm7 = sum */

    /* 2*center + sum */
    vaddpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm7, %ymm0

    /* multiply by 0.125 */
    vmulpd .LC0(%rip), %ymm0, %ymm0

    /* store */
    vmovupd %ymm0, (%rcx,%r11,8)

    addq $4, %r11
    jmp .Lloop_k_\@

.Lend_k_\@:
    incq %r10
    jmp .Lloop_j_\@

.Lend_j_\@:
    incq %r8
    jmp .Lloop_i_\@

.Lend_i_\@:
.endm

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r12            /* A */
    movq %rcx, %r13            /* B */
    movq %rsi, %rbx            /* n */

    /* n_bytes = n * 8 */
    leaq (,%rbx,8), %r14

    /* n2_bytes = n*n*8 */
    movq %rbx, %rax
    imulq %rbx, %rax
    imulq $8, %rax, %r15

.Lstep_loop:
    testq %rdi, %rdi
    jz .Lend_step_loop

    /* A -> B */
    PASS %r12, %r13

    /* B -> A */
    PASS %r13, %r12

    decq %rdi
    jmp .Lstep_loop

.Lend_step_loop:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
.LC0:
    .double 0.125, 0.125, 0.125, 0.125

    .section .note.GNU-stack,"",@progbits
