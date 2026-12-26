    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 * Sorts each consecutive group of 8 longs in place (insertion sort).
 * Uses only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8.
 */
sort8:
    shrq    $3, %rdi                /* rdi = number of groups (n / 8) */

.Lgroup_loop:
    testq   %rdi, %rdi
    je      .Ldone                  /* no groups left -> return */

    /* insertion sort of the 8 elements at (%rsi) ... 56(%rsi) */
    movl    $1, %ecx                /* i = 1 (zero-extends to rcx) */
.Louter:
    movq    (%rsi,%rcx,8), %rax     /* key = a[i] */
    leaq    -1(%rcx), %rdx          /* j = i - 1 */
.Linner:
    testq   %rdx, %rdx
    js      .Linsert                /* j < 0 -> insert key at a[0] */
    movq    (%rsi,%rdx,8), %r8      /* r8 = a[j] */
    cmpq    %rax, %r8               /* signed compare a[j] vs key */
    jle     .Linsert                /* a[j] <= key -> insert at a[j+1] */
    movq    %r8, 8(%rsi,%rdx,8)     /* a[j+1] = a[j] */
    decq    %rdx                    /* j-- */
    jmp     .Linner
.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)    /* a[j+1] = key */
    incq    %rcx                    /* i++ */
    cmpq    $8, %rcx
    jl      .Louter                 /* while i < 8 */

    addq    $64, %rsi               /* advance to next group */
    decq    %rdi
    jmp     .Lgroup_loop

.Ldone:
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
