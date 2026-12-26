/*
 * sort8(long n, long *a)
 *
 * Sorts every group of 8 consecutive elements a[8g..8g+7] in place,
 * in ascending order (signed 64-bit comparisons).  n is a positive
 * multiple of 8.  System V AMD64 ABI: n in %rdi, a in %rsi.
 *
 * Algorithm per group: plain insertion sort on 8 elements.
 */

        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        shrq    $3, %rdi              /* %rdi = number of groups = n / 8 */
        testq   %rdi, %rdi
        jz      .Lreturn              /* n == 0: nothing to do            */

.Lnext_group:
        /* ---- insertion sort the 8 longs starting at %rsi ---- */
        movl    $1, %ecx              /* i = 1  (i in %rcx)               */

.Louter:
        movq    (%rsi,%rcx,8), %rax   /* key = a[i]          (%rax)       */
        leaq    -1(%rcx), %rdx        /* j = i - 1           (%rdx)       */

.Linner:
        testq   %rdx, %rdx
        js      .Lstore               /* j < 0        -> insert key       */
        movq    (%rsi,%rdx,8), %r8    /* r8 = a[j]                        */
        cmpq    %rax, %r8             /* compare a[j] with key (signed)   */
        jle     .Lstore               /* a[j] <= key -> insert key        */
        movq    %r8, 8(%rsi,%rdx,8)   /* a[j+1] = a[j]   (shift right)    */
        decq    %rdx
        jmp     .Linner

.Lstore:
        movq    %rax, 8(%rsi,%rdx,8)  /* a[j+1] = key                     */

        incq    %rcx
        cmpq    $8, %rcx
        jl      .Louter               /* i = 1 .. 7                       */

        addq    $64, %rsi             /* next group: 8 longs = 64 bytes   */
        decq    %rdi
        jnz     .Lnext_group

.Lreturn:
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
