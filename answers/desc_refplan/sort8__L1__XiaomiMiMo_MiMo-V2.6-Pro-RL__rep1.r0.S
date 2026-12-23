        .text
        .globl  sort8
        .type   sort8, @function

# void sort8(long n, long *a)
#   %rdi = n   (positive multiple of 8)
#   %rsi = a
# Sorts every block of 8 consecutive elements in place (insertion sort per block).

sort8:
        shrq    $3, %rdi            /* %rdi = number of groups = n / 8        */
        testq   %rdi, %rdi
        je      .Ldone              /* nothing to do if n == 0               */

.Lgroup:
        movq    $1, %rcx            /* i = 1                                 */
.Louter:
        cmpq    $8, %rcx
        jae     .Ladvance           /* all 8 elements of the group placed    */

        movq    (%rsi,%rcx,8), %rax /* key = a[i]                            */
        movq    %rcx, %rdx
        decq    %rdx                /* j = i - 1                             */
.Linner:
        testq   %rdx, %rdx
        js      .Linsert            /* j < 0  -> stop shifting               */
        movq    (%rsi,%rdx,8), %r8  /* t = a[j]                              */
        cmpq    %rax, %r8
        jle     .Linsert            /* signed: a[j] <= key -> stop           */
        movq    %r8, 8(%rsi,%rdx,8) /* a[j+1] = a[j]                         */
        decq    %rdx
        jmp     .Linner

.Linsert:
        incq    %rdx
        movq    %rax, (%rsi,%rdx,8) /* a[j+1] = key                          */
        incq    %rcx                /* next i                                */
        jmp     .Louter

.Ladvance:
        addq    $64, %rsi           /* next group of 8 longs                 */
        decq    %rdi
        jne     .Lgroup

.Ldone:
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
