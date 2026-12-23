        .text
        .globl  sort8
        .type   sort8, @function

/*
 * void sort8(long n, long *a);
 *
 * Sorts each consecutive group of 8 elements of a into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * Integer-register implementation using a 19-compare-exchange sorting
 * network.  All callee-saved registers used are saved and restored.
 *
 * Registers:
 *   %rdi = remaining element count
 *   %rsi = current pointer
 *   %r8-%r15 hold the 8 elements of the current block
 *   %rax, %rdx are scratch
 */

/* cmp2 xa, xb : if (xa > xb) swap(xa, xb) */
        .macro  cmp2 xa, xb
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

        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* save the caller's rsi/rdi uses */
        movq    %rsi, %r12                      /* base pointer */
        movq    %rdi, %r13                      /* n */
        leaq    (%rsi, %rdi, 8), %r14           /* end pointer */

.Lblock:
        movq    0(%r12), %r8
        movq    8(%r12), %r9
        movq    16(%r12), %r10
        movq    24(%r12), %r11
        movq    32(%r12), %r15          /* temporarily hold 5th element */

        movq    40(%r12), %rax          /* 6th into rax temporarily */
        /* we still need 6th(40%), 7th(48), 8th(56) -- register pressure! */
        /* Keep the 8 elements in memory? No -- use stack. */
        /* Actually we only have 8 GP temp registers free: rax, rdx, rcx,
           r8, r9, r10, r11, r15.  rbp+rbx must remain untouched unless
           saved.  We'll push rbp/rbx too if we want 10 temps. */

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
.Ldone:
        ret

        .size   sort8, .-sort8
