	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* sorted */
    movq    %rdx, %r14        /* q */
    movq    %rcx, %r15        /* keys */
    movq    %r8,  %rbx        /* idx */

    xorl    %edi, %edi        /* t = 0 */

.Lkey_loop:
    cmpq    %rdi, %r14
    jge     .Ldone

    /* load key = keys[t] */
    movq    (%r15, %rdi, 8), %r9

    /* binary search: low=0, high=n */
    xorl    %eax, %eax        /* low = 0 */
    movq    %r12, %r10        /* high = n */

.Lbs_loop:
    cmpq    %r10, %rax
    jge     .Lbs_done         /* low >= high -> done */

    /* mid = (low + high) / 2 */
    movq    %rax, %r11
    addq    %r10, %r11
    sarq    $1, %r11

    /* if sorted[mid] >= key -> high = mid */
    cmpq    %r9, (%r13, %r11, 8)
    jge     .Lbs_high

    /* else -> low = mid + 1 */
    leaq    1(%r11), %rax
    jmp     .Lbs_loop

.Lbs_high:
    movq    %r11, %r10
    jmp     .Lbs_loop

.Lbs_done:
    /* idx[t] = low */
    movq    %rax, (%rbx, %rdi, 8)
    incq    %rdi
    jmp     .Lkey_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size lower_bound, .-lower_bound
