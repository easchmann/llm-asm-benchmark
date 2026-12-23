    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    movq    %rdx, %rbx              /* save q */
    xorl    %r9d, %r9d              /* t = 0 */

.Lquery_loop:
    cmpq    %rbx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %r10      /* key = keys[t] */
    xorl    %r11d, %r11d            /* lo = 0 */
    movq    %rdi, %rax              /* hi = n */

.Lsearch_loop:
    cmpq    %rax, %r11
    jge     .Lfound

    movq    %rax, %rdx
    subq    %r11, %rdx              /* hi - lo */
    shrq    $1, %rdx
    addq    %r11, %rdx              /* mid = lo + (hi - lo) / 2 */

    cmpq    %r10, (%rsi,%rdx,8)
    jl      .Lset_lo                /* sorted[mid] < key */

    movq    %rdx, %rax              /* hi = mid */
    jmp     .Lsearch_loop

.Lset_lo:
    leaq    1(%rdx), %r11           /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lfound:
    movq    %r11, (%r8,%r9,8)       /* idx[t] = lo */
    incq    %r9
    jmp     .Lquery_loop

.Ldone:
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
