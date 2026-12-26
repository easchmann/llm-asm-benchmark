    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r9           /* n */
    movq    %rdx, %r12          /* q */

.Lloop_keys:
    testq   %r12, %r12
    jz      .Ldone

    movq    (%rcx), %r14        /* key = *keys */

    /* binary search: lo = r15, hi = r13 */
    xorl    %r15d, %r15d        /* lo = 0 */
    movq    %r9, %r13           /* hi = n */

.Lbsearch:
    cmpq    %r13, %r15          /* if lo >= hi, done */
    jae     .Lbin_done

    movq    %r13, %rax
    subq    %r15, %rax
    shrq    $1, %rax
    addq    %r15, %rax          /* mid = (lo + hi) / 2 */
    movq    %rax, %r11

    movq    (%rsi,%r11,8), %r10 /* sorted[mid] */
    leaq    1(%r11), %rax       /* mid + 1 */

    cmpq    %r14, %r10
    cmovl   %rax, %r15          /* if sorted[mid] < key, lo = mid + 1 */
    cmovge  %r11, %r13          /* else hi = mid */

    jmp     .Lbsearch

.Lbin_done:
    movq    %r15, (%r8)         /* store lo */

    addq    $8, %rcx            /* keys++ */
    addq    $8, %r8             /* idx++ */
    decq    %r12
    jmp     .Lloop_keys

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size lower_bound, .-lower_bound
