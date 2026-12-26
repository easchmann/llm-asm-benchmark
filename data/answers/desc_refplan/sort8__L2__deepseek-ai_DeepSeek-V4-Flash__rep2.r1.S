/* sort8: sort each group of 8 longs in a */
.globl sort8
sort8:
    /* rdi = n, rsi = a */
    /* number of groups = n / 8 */
    shrq  $3, %rdi
    testq %rdi, %rdi
    jz    .Lend

.Lgroup_loop:
    /* insertion sort of 8 elements at (rsi) */
    movl  $1, %ecx
.Li_loop:
    movq  (%rsi,%rcx,8), %rax   /* key */
    leaq  -1(%rcx), %rdx        /* j = i-1 */

.Lj_loop:
    testq %rdx, %rdx
    js    .Lplace               /* j < 0 */
    movq  (%rsi,%rdx,8), %r8    /* a[j] */
    cmpq  %rax, %r8
    jle   .Lplace               /* a[j] <= key */
    movq  %r8, 8(%rsi,%rdx,8)   /* a[j+1] = a[j] */
    decq  %rdx
    jmp   .Lj_loop

.Lplace:
    movq  %rax, 8(%rsi,%rdx,8)  /* a[j+1] = key */
    incq  %rcx
    cmpq  $7, %rcx
    jle   .Li_loop

    addq  $64, %rsi
    decq  %rdi
    jnz   .Lgroup_loop

.Lend:
    ret
