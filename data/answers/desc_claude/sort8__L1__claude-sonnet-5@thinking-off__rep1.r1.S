.globl sort8
.text

.macro CMPSWAP ra, rb
    cmpq    \rb, \ra
    jle     1f
    xchgq   \ra, \rb
1:
.endm

sort8:
    /* n in rdi, a in rsi */
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    shrq    $3, %rdi        /* number of groups of 8 */
    testq   %rdi, %rdi
    jz      .Lpop_done

    movq    %rsi, %rax      /* rax = pointer to current group */

.Lgroup_loop:
    movq     0(%rax), %r8
    movq     8(%rax), %r9
    movq    16(%rax), %r10
    movq    24(%rax), %r11
    movq    32(%rax), %r12
    movq    40(%rax), %r13
    movq    48(%rax), %r14
    movq    56(%rax), %r15

    /* Bose-Nelson / Batcher sorting network for 8 elements */
    /* Stage 1 */
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15

    /* Stage 2 */
    CMPSWAP %r8, %r10
    CMPSWAP %r9, %r11
    CMPSWAP %r12, %r14
    CMPSWAP %r13, %r15

    /* Stage 3 */
    CMPSWAP %r9, %r10
    CMPSWAP %r13, %r14
    CMPSWAP %r8, %r12
    CMPSWAP %r9, %r13
    CMPSWAP %r10, %r14
    CMPSWAP %r11, %r15

    /* Stage 4 */
    CMPSWAP %r9, %r12
    CMPSWAP %r11, %r14
    CMPSWAP %r10, %r12
    CMPSWAP %r11, %r13
    CMPSWAP %r11, %r12

    movq    %r8,   0(%rax)
    movq    %r9,   8(%rax)
    movq    %r10, 16(%rax)
    movq    %r11, 24(%rax)
    movq    %r12, 32(%rax)
    movq    %r13, 40(%rax)
    movq    %r14, 48(%rax)
    movq    %r15, 56(%rax)

    addq    $64, %rax
    decq    %rdi
    jnz     .Lgroup_loop

.Lpop_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret
