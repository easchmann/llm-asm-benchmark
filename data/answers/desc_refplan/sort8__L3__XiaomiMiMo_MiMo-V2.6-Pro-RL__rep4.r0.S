    .text
    .globl sort8
    .type sort8, @function
sort8:
    /* void sort8(long n, long *a)
       rdi = n, rsi = a
       Sort each 8-element group at a[0..7], a[8..15], ... in ascending order. */

    sarq    $3, %rdi            /* rdi = number of 8-element groups (n >> 3) */
    testq   %rdi, %rdi
    jle     .Ldone              /* nothing to do if n <= 0 (n >= 8 in practice) */

.Lgroup:
    /* insertion sort of the 8 elements at %rsi + 8*0 ... %rsi + 8*7 */
    movq    $1, %rcx            /* i = 1 */

.Liloop:
    movq    (%rsi,%rcx,8), %rax /* key = elem[i] */
    leaq    -1(%rcx), %rdx      /* j = i - 1 */

.Ljloop:
    testq   %rdx, %rdx
    js      .Linsert            /* j < 0 -> stop */
    movq    (%rsi,%rdx,8), %r8  /* t = elem[j] */
    cmpq    %rax, %r8           /* compare t with key */
    jle     .Linsert            /* elem[j] <= key (signed) -> stop */
    movq    %r8, 8(%rsi,%rdx,8) /* elem[j+1] = elem[j] */
    decq    %rdx
    jmp     .Ljloop

.Linsert:
    movq    %rax, 8(%rsi,%rdx,8) /* elem[j+1] = key (j = -1 gives elem[0]) */
    incq    %rcx                 /* i++ */
    cmpq    $8, %rcx
    jl      .Liloop              /* signed compare: i is 1..7 */

    addq    $64, %rsi            /* next group of 8 longs */
    decq    %rdi
    jnz     .Lgroup

.Ldone:
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
