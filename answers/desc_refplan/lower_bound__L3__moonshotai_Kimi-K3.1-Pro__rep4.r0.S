        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        testq   %rdx, %rdx
        jle     .Ldone

.Lkey_loop:
        movq    (%rcx), %r10            /* key */
        xorl    %r11d, %r11d            /* lo = 0 */
        movq    %rdi, %rax              /* hi = n */

.Lsearch_loop:
        cmpq    %rax, %r11
        jae     .Lstore_result          /* lo >= hi */

        leaq    (%r11,%rax), %r9
        shrq    $1, %r9                 /* mid = (lo + hi) >> 1 */

        cmpq    %r10, (%rsi,%r9,8)
        jl      .Lelement_smaller       /* sorted[mid] < key, signed */

        movq    %r9, %rax               /* hi = mid */
        jmp     .Lsearch_loop

.Lelement_smaller:
        leaq    1(%r9), %r11            /* lo = mid + 1 */
        jmp     .Lsearch_loop

.Lstore_result:
        movq    %r11, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jne     .Lkey_loop

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
