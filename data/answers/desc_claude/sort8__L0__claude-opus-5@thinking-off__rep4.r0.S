    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *   %rdi = n (positive multiple of 8)
 *   %rsi = a
 *
 * Sorts each consecutive group of 8 longs in place using the given
 * 19-comparator sorting network, implemented branchlessly with cmov.
 */
sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* %rsi = current group pointer, %rdi = remaining elements */
.Lloop:
    movq    0(%rsi),  %rax     /* v0 */
    movq    8(%rsi),  %rbx     /* v1 */
    movq    16(%rsi), %rcx     /* v2 */
    movq    24(%rsi), %rdx     /* v3 */
    movq    32(%rsi), %r8      /* v4 */
    movq    40(%rsi), %r9      /* v5 */
    movq    48(%rsi), %r10     /* v6 */
    movq    56(%rsi), %r11     /* v7 */

/* macro-like expansion: SWAP(x,y) => min->x, max->y
 *   movq x,%r12 ; movq y,%r13
 *   cmpq %r13,%r12            (compute x - y)
 *   cmovg %r13,x ; cmovg %r12,y   -- but cmov needs flags preserved
 * We do: mov x->t1, y->t2, cmp t2,t1 ; cmovg t2,x ; cmovg t1,y
 * Since cmov does not affect flags, both cmovs use the same comparison.
 */

    /* {0,1} */
    movq    %rax, %r12
    movq    %rbx, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rax
    cmovg   %r12, %rbx

    /* {2,3} */
    movq    %rcx, %r12
    movq    %rdx, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rcx
    cmovg   %r12, %rdx

    /* {4,5} */
    movq    %r8,  %r12
    movq    %r9,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %r8
    cmovg   %r12, %r9

    /* {6,7} */
    movq    %r10, %r12
    movq    %r11, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %r10
    cmovg   %r12, %r11

    /* {0,2} */
    movq    %rax, %r12
    movq    %rcx, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rax
    cmovg   %r12, %rcx

    /* {1,3} */
    movq    %rbx, %r12
    movq    %rdx, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rbx
    cmovg   %r12, %rdx

    /* {4,6} */
    movq    %r8,  %r12
    movq    %r10, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %r8
    cmovg   %r12, %r10

    /* {5,7} */
    movq    %r9,  %r12
    movq    %r11, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %r9
    cmovg   %r12, %r11

    /* {1,2} */
    movq    %rbx, %r12
    movq    %rcx, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rbx
    cmovg   %r12, %rcx

    /* {5,6} */
    movq    %r9,  %r12
    movq    %r10, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %r9
    cmovg   %r12, %r10

    /* {0,4} */
    movq    %rax, %r12
    movq    %r8,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rax
    cmovg   %r12, %r8

    /* {3,7} */
    movq    %rdx, %r12
    movq    %r11, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rdx
    cmovg   %r12, %r11

    /* {1,5} */
    movq    %rbx, %r12
    movq    %r9,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rbx
    cmovg   %r12, %r9

    /* {2,6} */
    movq    %rcx, %r12
    movq    %r10, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rcx
    cmovg   %r12, %r10

    /* {1,4} */
    movq    %rbx, %r12
    movq    %r8,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rbx
    cmovg   %r12, %r8

    /* {3,6} */
    movq    %rdx, %r12
    movq    %r10, %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rdx
    cmovg   %r12, %r10

    /* {2,4} */
    movq    %rcx, %r12
    movq    %r8,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rcx
    cmovg   %r12, %r8

    /* {3,5} */
    movq    %rdx, %r12
    movq    %r9,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rdx
    cmovg   %r12, %r9

    /* {3,4} */
    movq    %rdx, %r12
    movq    %r8,  %r13
    cmpq    %r13, %r12
    cmovg   %r13, %rdx
    cmovg   %r12, %r8

    movq    %rax, 0(%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jg      .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
