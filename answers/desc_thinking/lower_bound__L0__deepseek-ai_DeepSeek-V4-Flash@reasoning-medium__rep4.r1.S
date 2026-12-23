    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve arguments in callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* sorted */
    movq    %rdx, %r14          /* q */
    movq    %rcx, %r15          /* keys */
    movq    %r8,  %rbx          /* idx */

    xorq    %r9, %r9            /* t = 0 */

.Louter:
    cmpq    %r14, %r9
    jge     .Ldone

    /* key = keys[t] */
    movq    (%r15,%r9,8), %r10

    /* lo = 0, hi = n */
    xorl    %r11d, %r11d        /* lo */
    movq    %r12, %rbp          /* hi */

.Linner:
    cmpq    %rbp, %r11
    jge     .Lstore

    /* mid = lo + (hi - lo) / 2 */
    movq    %rbp, %rax
    subq    %r11, %rax
    shrq    %rax
    addq    %r11, %rax          /* rax = mid */

    /* if (sorted[mid] < key) lo = mid + 1 else hi = mid */
    movq    (%r13,%rax,8), %rcx
    cmpq    %r10, %rcx
    jge     .Lelse
    leaq    1(%rax), %r11
    jmp     .Linner

.Lelse:
    movq    %rax, %rbp
    jmp     .Linner

.Lstore:
    /* idx[t] = lo */
    movq    %r11, (%rbx,%r9,8)
    incq    %r9
    jmp     .Louter

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
