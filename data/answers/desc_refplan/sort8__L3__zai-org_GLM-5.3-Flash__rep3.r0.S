    .text
    .globl sort8
    .type  sort8, @function

/*
 * void sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 signed 64-bit elements of a[]
 * into ascending order, in place, using insertion sort.
 *
 * Register usage (System V):
 *   rdi - on entry: n; converted to number of groups (n >> 3), loop counter
 *   rsi - pointer to the current group; advances by 64 bytes per group
 *   rcx - outer index i (1..7)
 *   rax - key = a[i]
 *   rdx - inner index j (i-1 down to -1)
 *   r8  - temporary: a[j]
 * Only caller-saved registers are used; nothing is saved on the stack.
 */
sort8:
    sarq  $3, %rdi            /* number of groups = n / 8  (n is a positive
                                 multiple of 8, so sar == shr == idiv) */

.Lgroup:
    testq %rdi, %rdi          /* any groups left? */
    je    .Ldone
    movq  $1, %rcx            /* i = 1 */

.Louter:
    movq  (%rsi,%rcx,8), %rax /* key = a[i] */
    leaq  -1(%rcx), %rdx      /* j = i - 1 */

.Linner:
    testq %rdx, %rdx          /* j >= 0 ? (checked before the load, so we
                                 never read outside the current group) */
    js    .Lplace
    movq  (%rsi,%rdx,8), %r8  /* r8 = a[j] */
    cmpq  %rax, %r8           /* a[j] > key ?  (signed comparison) */
    jle   .Lplace
    movq  %r8, 8(%rsi,%rdx,8) /* a[j+1] = a[j] */
    decq  %rdx                /* j = j - 1 */
    jmp   .Linner

.Lplace:
    movq  %rax, 8(%rsi,%rdx,8) /* a[j+1] = key */
    incq  %rcx                 /* i = i + 1 */
    cmpq  $8, %rcx
    jb    .Louter              /* next i while i <= 7 */

    addq  $64, %rsi            /* advance to the next group */
    decq  %rdi                 /* one group done */
    jmp   .Lgroup

.Ldone:
    ret

.size sort8, .-sort8
