.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    movq    %rdx, %r9              /* remaining queries */

.Lquery:
    movq    (%rcx), %r10           /* key */
    xorl    %eax, %eax             /* lo = 0 */
    movq    %rdi, %r11             /* hi = n */

.Lsearch:
    cmpq    %r11, %rax
    jae     .Lfound                /* lo == hi */

    movq    %r11, %rdx
    subq    %rax, %rdx
    shrq    $1, %rdx
    addq    %rax, %rdx             /* mid = lo + (hi - lo) / 2 */

    cmpq    %r10, (%rsi,%rdx,8)
    jge     .Lgreater_equal        /* signed: sorted[mid] >= key */

    leaq    1(%rdx), %rax          /* lo = mid + 1 */
    jmp     .Lsearch

.Lgreater_equal:
    movq    %rdx, %r11             /* hi = mid */
    jmp     .Lsearch

.Lfound:
    movq    %rax, (%r8)            /* idx[t] = lo */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jne     .Lquery

    ret

.size lower_bound, .-lower_bound
.section .note.GNU-stack,"",@progbits
