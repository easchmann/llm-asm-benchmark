/* sort8: sort each group of 8 consecutive long elements in place.
 *
 * void sort8(long n, long *a);
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Algorithm: per group of 8, a scalar insertion sort with a signed
 * comparison.  Only caller-saved registers are used; no stack, no calls.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

sort8:
        shrq    $3, %rdi            /* rdi = number of groups = n/8 */
        jmp     .Lgroup_test

        .p2align 4
.Lgroup_loop:
        /* insertion sort the 8 elements at (%rsi) .. 56(%rsi) */
        movq    $1, %rcx            /* i = 1 */
.Li_loop:
        cmpq    $8, %rcx
        jge     .Lgroup_next        /* all 7 insertions done */
        movq    (%rsi,%rcx,8), %rax /* key = a[i] */
        leaq    -1(%rcx), %rdx      /* j = i - 1 */

.Lj_loop:
        testq   %rdx, %rdx
        js      .Lj_done            /* j < 0: stop before any load */
        movq    (%rsi,%rdx,8), %r8  /* r8 = a[j] */
        cmpq    %rax, %r8
        jle     .Lj_done            /* a[j] <= key (signed): stop */
        movq    %r8, 8(%rsi,%rdx,8) /* a[j+1] = a[j] */
        decq    %rdx
        jmp     .Lj_loop

.Lj_done:
        movq    %rax, 8(%rsi,%rdx,8) /* a[j+1] = key */
        incq    %rcx
        jmp     .Li_loop

.Lgroup_next:
        addq    $64, %rsi           /* next group of 8 longs */
        decq    %rdi

.Lgroup_test:
        testq   %rdi, %rdi
        jnz     .Lgroup_loop

        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
