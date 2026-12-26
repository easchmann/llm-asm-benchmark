        .text
        .globl  sort8
        .type   sort8, @function

/*
 * void sort8(long n, long *a);
 *
 * Sorts each consecutive group of 8 elements of a into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * Uses a sorting network on 8 elements (19 compare-exchange nodes) applied
 * to each group of 8.  Pop x86-64 systrace:  only scalar integer instructions
 * (SSE2/AVX/AVX2 are allowed but not required).
 */

/* cmp2x a,b : if (a > b) swap(a,b) */
        .macro  cmp2x xa, xb
        cmpq    \xa, \xb
        jge     1f
        movq    \xa, %rax
        movq    \xb, \xa
        movq    %rax, \xb
1:
        .endm

sort8:
        testq   %rdi, %rdi
        jle     .Ldone
        leaq    (%rsi, %rdi, 8), %rcx          /* end pointer */

.Lblock:
        movq    0(%rsi), %r8
        movq    8(%rsi), %r9
        movq    16(%rsi), %r10
        movq    24(%rsi), %r11
        movq    32(%rsi), %r12
        movq    40(%rsi), %r13
        movq    48(%rsi), %r14
        movq    56(%rsi), %r15

        /* ---- sorting network (8 inputs, 19 compare-exchanges) ---- */
        cmp2x   %r8, %r12
        cmp2x   %r9, %r13
        cmp2x   %r10, %r14
        cmp2x   %r11, %r15
        cmp2x   %r8, %r10
        cmp2x   %r9, %r11
        cmp2x   %r12, %r14
        cmp2x   %r13, %r15
        cmp2x   %r10, %r12
        cmp2x   %r11, %r13
        cmp2x   %r9, %r10
        cmp2x   %r13, %r14
        cmp2x   %r8, %r9
        cmp2x   %r12, %r13
        cmp2x   %r14, %r15
        cmp2x   %r9, %r12
        cmp2x   %r11, %r14
        cmp2x   %r10, %r11
        cmp2x   %r13, %r14

        movq    %r8, 0(%rsi)
        movq    %r9, 8(%rsi)
        movq    %r10, 16(%rsi)
        movq    %r11, 24(%rsi)
        movq    %r12, 32(%rsi)
        movq    %r13, 40(%rsi)
        movq    %r14, 48(%rsi)
        movq    %r15, 56(%rsi)

        addq    $64, %rsi
        cmpq    %rcx, %rsi
        jb      .Lblock

.Ldone:
        ret

        .size   sort8, .-sort8
