/* sort8: sorts each consecutive group of 8 longs in place.
 * void sort8(long n, long *a);  n > 0, multiple of 8.
 * Each group is loaded into r8..r15, sorted with a branchless
 * 19-comparator sorting network (cmp + cmov), and stored back.
 * r12-r15 are callee-saved, so they are pushed on entry and popped on exit.
 */

    .text
    .globl sort8
    .type sort8, @function

/* Compare-exchange: afterwards \a = min(\a, \b) and \b = max(\a, \b).
 * Uses rax and rcx as scratch (caller-saved). Flags from "cmp" drive both cmovs. */
    .macro CE a, b
    mov     \a, %rax
    mov     \b, %rcx
    cmp     %rcx, %rax          /* flags = rax - rcx */
    cmovg   %rcx, \a            /* if a > b: a = b (min) */
    cmovg   %rax, \b            /* if a > b: b = old a (max) */
    .endm

sort8:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    shr     $3, %rdi            /* rdi = number of groups = n / 8 */
    jz      2f
1:
    mov     0(%rsi),  %r8       /* e0 */
    mov     8(%rsi),  %r9       /* e1 */
    mov     16(%rsi), %r10      /* e2 */
    mov     24(%rsi), %r11      /* e3 */
    mov     32(%rsi), %r12      /* e4 */
    mov     40(%rsi), %r13      /* e5 */
    mov     48(%rsi), %r14      /* e6 */
    mov     56(%rsi), %r15      /* e7 */

    /* 19-comparator sorting network for 8 inputs, 6 layers */
    CE      %r8,  %r10          /* (0,2) */
    CE      %r9,  %r11          /* (1,3) */
    CE      %r12, %r14          /* (4,6) */
    CE      %r13, %r15          /* (5,7) */

    CE      %r8,  %r12          /* (0,4) */
    CE      %r9,  %r13          /* (1,5) */
    CE      %r10, %r14          /* (2,6) */
    CE      %r11, %r15          /* (3,7) */

    CE      %r8,  %r9           /* (0,1) */
    CE      %r10, %r11          /* (2,3) */
    CE      %r12, %r13          /* (4,5) */
    CE      %r14, %r15          /* (6,7) */

    CE      %r10, %r12          /* (2,4) */
    CE      %r11, %r13          /* (3,5) */

    CE      %r9,  %r12          /* (1,4) */
    CE      %r11, %r14          /* (3,6) */

    CE      %r9,  %r10          /* (1,2) */
    CE      %r11, %r12          /* (3,4) */
    CE      %r13, %r14          /* (5,6) */

    mov     %r8,  0(%rsi)
    mov     %r9,  8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    add     $64, %rsi
    dec     %rdi
    jnz     1b
2:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
