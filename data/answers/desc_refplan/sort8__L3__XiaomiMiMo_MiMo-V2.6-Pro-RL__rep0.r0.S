/*
 * void sort8(long n, long *a);
 *
 * Sorts every consecutive group of 8 longs in place (ascending, signed).
 * n is a positive multiple of 8.
 *
 * System V AMD64: n in %rdi, a in %rsi.
 */

        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        shrq    $3, %rdi                /* group count = n / 8            */
        testq   %rdi, %rdi
        jz      .Lret                   /* safety for n == 0             */

        .p2align 4,,15
.Lgroup:
        movl    $1, %ecx                /* i = 1 .. 7                    */

        .p2align 4,,15
.Louter:
        movq    (%rsi,%rcx,8), %rax     /* key = group[i]                */
        leaq    -1(%rcx), %rdx          /* j = i - 1                     */
        jmp     .Linner_test

        .p2align 4,,15
.Linner_body:
        movq    (%rsi,%rdx,8), %r8      /* r8 = group[j]                 */
        movq    %r8, 8(%rsi,%rdx,8)     /* group[j+1] = group[j]         */
        decq    %rdx                    /* j--                           */

.Linner_test:
        testq   %rdx, %rdx
        js      .Linsert                /* j < 0  ->  insertion point    */
        cmpq    %rax, (%rsi,%rdx,8)     /* group[j] > key ? (signed)     */
        jg      .Linner_body

.Linsert:
        /* j == -1 gives offset 8*(-1) + 8 == 0, i.e. group[0] */
        movq    %rax, 8(%rsi,%rdx,8)    /* group[j+1] = key              */

        incq    %rcx                    /* i++                           */
        cmpq    $8, %rcx
        jl      .Louter

        addq    $64, %rsi               /* next group of 8 longs         */
        decq    %rdi
        jnz     .Lgroup

.Lret:
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
