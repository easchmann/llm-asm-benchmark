.globl sort8
.type sort8, @function
sort8:
    /* rdi = n, rsi = a */
    shrq    $3, %rdi            /* number of groups = n / 8 */
    testq   %rdi, %rdi
    je      .Ldone              /* no groups (shouldn't happen since n>0) */

.Lgroup_loop:
    /* insertion sort for group at rsi */
    movl    $1, %ecx            /* i = 1 */
.Louter:
    cmpl    $8, %ecx
    jge     .Lnext_group

    movq    (%rsi,%rcx,8), %rax /* key = a[i] */
    movl    %ecx, %edx
    decl    %edx                /* j = i - 1 */

.Linner:
    testl   %edx, %edx
    js      .Lstore             /* j < 0 -> exit inner loop */
    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Lstore             /* a[j] <= key -> exit */

    /* a[j+1] = a[j] */
    movq    %r8, 8(%rsi,%rdx,8)
    decl    %edx
    jmp     .Linner

.Lstore:
    /* a[j+1] = key */
    movq    %rax, 8(%rsi,%rdx,8)

    incl    %ecx
    jmp     .Louter

.Lnext_group:
    addq    $64, %rsi           /* next group */
    decl    %edi
    jnz     .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8
