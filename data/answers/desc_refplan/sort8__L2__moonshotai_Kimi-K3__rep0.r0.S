/* sort8(long n, long *a)
 *
 * Sort each block of 8 signed 64-bit elements of a in place
 * (stable insertion sort per block).  n is a positive multiple of 8.
 *
 * System V calling convention: n in rdi, a in rsi.
 * Uses only caller-saved registers; no stack usage.
 */
    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    shrq    $3, %rdi                /* rdi = number of groups (n / 8) */
    jz      .Ldone                  /* n == 0: nothing to do */
.Lgroup:
    movl    $1, %ecx                /* i = 1 */
.Louter:                            /* for i = 1 .. 7 */
    movq    (%rsi,%rcx,8), %rax     /* rax = key = a[i] */
    leaq    -1(%rcx), %rdx          /* j = i - 1 */
.Linner:                            /* while (j >= 0 && a[j] > key) */
    testq   %rdx, %rdx
    js      .Linsert                /* j < 0: stop */
    movq    (%rsi,%rdx,8), %r8      /* r8 = a[j] */
    cmpq    %rax, %r8
    jle     .Linsert                /* a[j] <= key (signed): stop */
    movq    %r8, 8(%rsi,%rdx,8)     /* a[j+1] = a[j] */
    decq    %rdx                    /* j-- */
    jmp     .Linner
.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)    /* a[j+1] = key */
    incq    %rcx                    /* i++ */
    cmpq    $8, %rcx
    jb      .Louter                 /* i < 8: continue */
    addq    $64, %rsi               /* advance to next group */
    decq    %rdi
    jnz     .Lgroup
.Ldone:
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
