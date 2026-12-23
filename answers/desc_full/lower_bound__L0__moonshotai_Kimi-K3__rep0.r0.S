    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
.Lnext_query:
    movq    (%rcx), %r9             /* key = *keys */
    xorl    %eax, %eax              /* lo = 0 */
    movq    %rdi, %r10              /* hi = n */

.Lsearch:
    cmpq    %r10, %rax
    jge     .Lfound                 /* while (lo < hi) */

    movq    %r10, %r11
    subq    %rax, %r11
    shrq    $1, %r11
    addq    %rax, %r11              /* mid = lo + (hi - lo) / 2 */

    cmpq    %r9, (%rsi,%r11,8)
    jge     .Lleft_half             /* sorted[mid] >= key */

    leaq    1(%r11), %rax           /* lo = mid + 1 */
    jmp     .Lsearch

.Lleft_half:
    movq    %r11, %r10              /* hi = mid */
    jmp     .Lsearch

.Lfound:
    movq    %rax, (%r8)             /* *idx = lo */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_query

    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
