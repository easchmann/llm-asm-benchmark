    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lreturn

.Lkey_loop:
    movq    (%rcx), %r10          /* current key */
    xorl    %r11d, %r11d          /* lo = 0 */
    movq    %rdi, %rax            /* hi = n */

.Lsearch_loop:
    cmpq    %rax, %r11
    jae     .Lstore_index         /* search ends when lo == hi */

    /* mid = lo + ((hi - lo) >> 1), avoiding addition overflow */
    movq    %rax, %r9
    subq    %r11, %r9
    shrq    $1, %r9
    addq    %r11, %r9

    /* Signed comparison: sorted[mid] < key */
    cmpq    %r10, (%rsi,%r9,8)
    jl      .Lsearch_right

    movq    %r9, %rax             /* hi = mid */
    jmp     .Lsearch_loop

.Lsearch_right:
    leaq    1(%r9), %r11          /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lstore_index:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Lreturn:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
