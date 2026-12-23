    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved / fixed registers */
    movq    %rdi, %r14          /* r14 = n */
    movq    %rsi, %rbx          /* rbx = sorted */
    movq    %rcx, %r12          /* r12 = keys */
    movq    %r8,  %r13          /* r13 = idx */
    /* rdx = q is kept in rdx for outer loop */

    xorl    %r15d, %r15d        /* r15 = t = 0 */

.Louter_loop:
    cmpq    %rdx, %r15          /* if t >= q, done */
    jge     .Ldone

    /* Load keys[t] into r8 */
    movq    (%r12,%r15,8), %r8

    /* Binary search: lo=0, hi=n */
    xorl    %r9d, %r9d          /* r9 = lo = 0 */
    movq    %r14, %r10          /* r10 = hi = n */

.Lbs_check:
    cmpq    %r10, %r9
    jge     .Lbs_done

    /* mid = (lo + hi) >> 1 */
    leaq    (%r9,%r10), %r11
    shrq    $1, %r11

    /* compare sorted[mid] and key */
    movq    (%rbx,%r11,8), %rax
    cmpq    %r8, %rax
    jl      .Lbs_lo_mid

    /* sorted[mid] >= key => hi = mid */
    movq    %r11, %r10
    jmp     .Lbs_check

.Lbs_lo_mid:
    /* sorted[mid] < key => lo = mid+1 */
    leaq    1(%r11), %r9
    jmp     .Lbs_check

.Lbs_done:
    /* store result: idx[t] = lo */
    movq    %r9, (%r13,%r15,8)

    /* t++ */
    incq    %r15
    jmp     .Louter_loop

.Ldone:
    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
