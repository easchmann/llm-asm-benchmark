/* sort8: sort each group of 8 consecutive longs in ascending order.
 *
 * void sort8(long n, long *a)
 *
 * SysV:  rdi = n (positive multiple of 8), rsi = a (in/out, sorted in place).
 * Implementation: scalar insertion sort over each block of 8 elements.
 * Only caller-saved registers are used; nothing is saved/restored.
 */
    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq    $3, %rdi                    /* rdi = number of groups (n / 8) */

.Lgroup_loop:                           /* one iteration per group, a = rsi */
    movq    $1, %rcx                    /* i = 1 */
.Louter_loop:                           /* insert a[i] into a[0..i-1] */
    movq    (%rsi,%rcx,8), %rax         /* key = a[i] */
    leaq    -1(%rcx), %rdx              /* j = i - 1 */
.Linner_loop:                           /* while j >= 0 and a[j] > key: shift */
    testq   %rdx, %rdx
    js      .Linsert                    /* j < 0: stop, insert at slot 0 */
    movq    (%rsi,%rdx,8), %r8          /* r8 = a[j] */
    cmpq    %rax, %r8
    jle     .Linsert                    /* a[j] <= key (signed): stop */
    movq    %r8, 8(%rsi,%rdx,8)         /* a[j+1] = a[j] */
    decq    %rdx                        /* j-- */
    jmp     .Linner_loop
.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)        /* a[j+1] = key */
    incq    %rcx                        /* i++ */
    cmpq    $8, %rcx
    jl      .Louter_loop

    addq    $64, %rsi                   /* advance to next group of 8 */
    decq    %rdi
    jne     .Lgroup_loop
    ret
    .size sort8, . - sort8

    .section .note.GNU-stack,"",@progbits
