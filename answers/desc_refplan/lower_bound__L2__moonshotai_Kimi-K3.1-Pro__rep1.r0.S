    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lreturn

.Lnext_key:
    movq    (%rcx), %r10          /* current key */
    xorl    %r11d, %r11d          /* lo = 0 */
    movq    %rdi, %rax            /* hi = n */

.Lsearch:
    cmpq    %rax, %r11
    jge     .Lstore_index         /* lo >= hi */

    leaq    (%r11, %rax), %r9
    shrq    $1, %r9               /* mid = (lo + hi) >> 1 */

    cmpq    (%rsi, %r9, 8), %r10  /* compare key with sorted[mid] */
    jle     .Lset_hi              /* key <= sorted[mid] */

    leaq    1(%r9), %r11          /* sorted[mid] < key: lo = mid + 1 */
    jmp     .Lsearch

.Lset_hi:
    movq    %r9, %rax             /* hi = mid */
    jmp     .Lsearch

.Lstore_index:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_key

.Lreturn:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
