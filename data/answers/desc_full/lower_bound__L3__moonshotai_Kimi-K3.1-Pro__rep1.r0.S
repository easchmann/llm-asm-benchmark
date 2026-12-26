.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

.Lkey_loop:
    movq    (%rcx), %r9         /* current key */
    xorl    %eax, %eax          /* lo = 0 */
    movq    %rdi, %r10          /* hi = n */

.Lsearch_loop:
    cmpq    %r10, %rax
    jae     .Lfound             /* lo >= hi */

    /* mid = lo + (hi - lo) / 2 */
    movq    %r10, %r11
    subq    %rax, %r11
    shrq    $1, %r11
    addq    %rax, %r11

    /* If sorted[mid] < key, search the right half. */
    cmpq    %r9, (%rsi,%r11,8)
    jl      .Lbelow_key

    movq    %r11, %r10          /* hi = mid */
    jmp     .Lsearch_loop

.Lbelow_key:
    leaq    1(%r11), %rax       /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lfound:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop
    ret

.size lower_bound, .-lower_bound
.section .note.GNU-stack,"",@progbits
