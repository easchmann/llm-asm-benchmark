    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx

    /* r9 = one-past-the-end of keys */
    leaq    (%rcx,%rdx,8), %r9

.Lquery_loop:
    movq    (%rcx), %rdx          /* key */
    xorl    %r10d, %r10d          /* lo = 0 */
    movq    %rdi, %r11            /* hi = n */

.Lsearch_loop:
    /* mid = lo + (hi - lo) / 2 */
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    %rax
    addq    %r10, %rax

    leaq    1(%rax), %rbx         /* mid + 1 */

    /* Compare sorted[mid] with key, preserving signed-long ordering. */
    cmpq    %rdx, (%rsi,%rax,8)
    cmovlq  %rbx, %r10            /* sorted[mid] < key: lo = mid + 1 */
    cmovgeq %rax, %r11            /* otherwise:          hi = mid     */

    cmpq    %r10, %r11
    ja      .Lsearch_loop         /* continue while hi > lo */

    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %r9, %rcx
    jne     .Lquery_loop

    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
