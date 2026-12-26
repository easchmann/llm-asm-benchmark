/* sort8.S - Sort each consecutive group of 8 long integers in ascending order.
 *
 * void sort8(long n, long *a);
 *
 * n must be a positive multiple of 8.
 * The array a is sorted in place, group by group.
 */

/* Comparator macro: compare-swap registers %1 and %2 (signed 64-bit).
 * Uses %rax as temporary. After execution, %1 <= %2. */
.macro CSWAP reg1 reg2
    mov     \reg1, %rax
    cmp     \reg2, \reg1      /* Compute reg1 - reg2 for signed comparison */
    cmovg   \reg2, \reg1      /* If reg1 > reg2, reg1 = reg2 */
    cmovg   %rax, \reg2       /* If reg1 > reg2, reg2 = old reg1 */
.endm

.text
.balign 16
.globl sort8
.type sort8, @function

sort8:
    /* Prologue: save callee-saved registers */
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* RCX = number of groups = n / 8 */
    mov     %rdi, %rcx
    shr     $3, %rcx

.Lgroup_loop:
    /* Load 8 elements from memory (RSI) into registers R8-R15 */
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    /* 19-comparator sorting network (Batcher's odd-even merge for 8 elements) */
    /* Sort first 4 (indices 0-3) and last 4 (indices 4-7) */
    CSWAP   %r8, %r9      /* (0,1) */
    CSWAP   %r10, %r11    /* (2,3) */
    CSWAP   %r12, %r13    /* (4,5) */
    CSWAP   %r14, %r15    /* (6,7) */

    CSWAP   %r8, %r10     /* (0,2) */
    CSWAP   %r9, %r11     /* (1,3) */
    CSWAP   %r12, %r14    /* (4,6) */
    CSWAP   %r13, %r15    /* (5,7) */

    CSWAP   %r9, %r10     /* (1,2) */
    CSWAP   %r13, %r14    /* (5,6) */

    /* Merge the two sorted halves */
    CSWAP   %r8, %r12     /* (0,4) */
    CSWAP   %r11, %r15    /* (3,7) */
    CSWAP   %r10, %r14    /* (2,6) */
    CSWAP   %r9, %r13     /* (1,5) */

    CSWAP   %r10, %r12    /* (2,4) */
    CSWAP   %r11, %r13    /* (3,5) */

    CSWAP   %r9, %r10     /* (1,2) */
    CSWAP   %r11, %r12    /* (3,4) */
    CSWAP   %r13, %r14    /* (5,6) */

    /* Store sorted 8 elements back to memory */
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    /* Advance to next group */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lgroup_loop

    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size sort8, .-sort8
