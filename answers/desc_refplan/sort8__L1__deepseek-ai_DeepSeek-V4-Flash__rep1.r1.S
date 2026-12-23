.globl sort8
.type sort8, @function
sort8:
    /* rdi = n, rsi = a */
    shrq    $3, %rdi            /* number of groups = n / 8 */
    testq   %rdi, %rdi
    je      .Ldone              /* no groups (shouldn't happen since n>0) */

.Lgroup_loop:
    /* insertion sort for group at rsi */
    movq    $1, %rcx            /* i = 1 (full 64-bit) */
.Louter:
    cmpq    $8, %rcx
    jge     .Lnext_group

    movq    (%rsi,%rcx,8), %rax /* key = a[i] */
    movq    %rcx, %rdx
    decq    %rdx                /* j = i - 1 (full 64-bit) */

.Linner:
    testq   %rdx, %rdx
    js      .Lstore             /* j < 0 -> exit inner loop */
    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Lstore             /* a[j] <= key -> exit */

    /* a[j+1] = a[j] */
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner

.Lstore:
    /* a[j+1] = key */
    movq    %rax, 8(%rsi,%rdx,8)

    incq    %rcx
    jmp     .Louter

.Lnext_group:
    addq    $64, %rsi           /* next group */
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8
