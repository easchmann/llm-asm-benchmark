/*
 * sort8(long n, long *a)
 *
 * Sorts each group of 8 consecutive 64-bit signed elements of a[] into
 * ascending order, in place.  n is a positive multiple of 8.
 *
 * System V AMD64: n in %rdi, a in %rsi.  Only caller-saved registers are
 * used, nothing is saved/restored, no calls are made.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        shrq    $3, %rdi                /* rdi = number of groups = n/8   */
        testq   %rdi, %rdi
        je      .Ldone                  /* defensive: no groups           */

.Lgroup:
        /*
         * Insertion sort of the 8 elements at (%rsi + 8*0) .. (%rsi + 8*7).
         * rcx : outer index i (1 .. 7)
         * rax : key = a[i]
         * rdx : inner index j
         * r8  : temp holding a[j]
         */
        movl    $1, %ecx                /* i = 1 (zeroes upper bits too)  */

.Li_loop:
        movq    (%rsi,%rcx,8), %rax     /* key = a[i]                     */
        leaq    -1(%rcx), %rdx          /* j = i - 1                      */

.Lj_loop:
        testq   %rdx, %rdx
        jl      .Lj_done                /* j < 0 -> insert here           */
        movq    (%rsi,%rdx,8), %r8      /* r8 = a[j]                      */
        cmpq    %rax, %r8               /* a[j] (signed) vs key           */
        jle     .Lj_done                /* stop if a[j] <= key            */
        movq    %r8, 8(%rsi,%rdx,8)     /* a[j+1] = a[j]                  */
        decq    %rdx
        jmp     .Lj_loop

.Lj_done:
        movq    %rax, 8(%rsi,%rdx,8)    /* a[j+1] = key                   */
        incq    %rcx                    /* i++                            */
        cmpq    $8, %rcx
        jl      .Li_loop                /* i = 1..7                       */

        /* next group of 8 */
        addq    $64, %rsi               /* advance pointer by 8 longs     */
        decq    %rdi                    /* one group done                 */
        jne     .Lgroup

.Ldone:
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
