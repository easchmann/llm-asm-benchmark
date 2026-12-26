    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

.Lquery_loop:
    movq    (%rcx), %r9             /* current key */
    xorl    %r10d, %r10d            /* lo = 0 */
    movq    %rdi, %r11              /* hi = n */

.Lsearch_loop:
    cmpq    %r11, %r10
    jae     .Lsearch_done           /* search while lo < hi */

    /* mid = lo + ((hi - lo) >> 1) */
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax

    /* If sorted[mid] >= key, search left; otherwise search right. */
    cmpq    %r9, (%rsi,%rax,8)
    jge     .Lmove_hi

    leaq    1(%rax), %r10           /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lmove_hi:
    movq    %rax, %r11              /* hi = mid */
    jmp     .Lsearch_loop

.Lsearch_done:
    movq    %r10, (%r8)             /* idx[i] = lo */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lquery_loop

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
