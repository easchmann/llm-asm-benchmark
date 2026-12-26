.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements), rsi = a (pointer to array) */
    /* n is a positive multiple of 8 */
    /* Convert n to number of groups (n / 8) */
    shrq    $3, %rdi               /* rdi = n / 8 */
    testq   %rdi, %rdi
    jz      .Lend                  /* no groups, return */

.Lgroup_loop:
    /* Process one group of 8 elements at rsi */
    /* Insertion sort on 8 elements */
    movq    $1, %rcx               /* i = 1 */

.Louter_loop:
    /* key = a[i] */
    movq    (%rsi, %rcx, 8), %rax
    /* j = i - 1 */
    leaq    -1(%rcx), %rdx

.Linner_loop:
    /* while j >= 0 */
    testq   %rdx, %rdx
    js      .Linsert               /* j < 0, exit inner loop */
    /* if a[j] <= key, exit inner loop */
    cmpq    %rax, (%rsi, %rdx, 8)
    jle     .Linsert
    /* a[j+1] = a[j] */
    movq    (%rsi, %rdx, 8), %r8
    movq    %r8, 8(%rsi, %rdx, 8)
    /* j-- */
    decq    %rdx
    jmp     .Linner_loop

.Linsert:
    /* a[j+1] = key */
    movq    %rax, 8(%rsi, %rdx, 8)
    /* i++ */
    incq    %rcx
    cmpq    $8, %rcx
    jne     .Louter_loop

    /* Advance to next group */
    addq    $64, %rsi              /* 8 elements * 8 bytes = 64 bytes */
    decq    %rdi
    jnz     .Lgroup_loop

.Lend:
    ret

.size sort8, .-sort8
