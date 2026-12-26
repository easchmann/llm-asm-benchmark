.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq   %rbx                    /* preserve callee-saved register */
    xorl    %r9d, %r9d              /* t = 0 */

.Louter_loop:
    cmpq    %rdx, %r9
    jge     .Ldone                  /* stop when t >= q */

    movq    (%rcx,%r9,8), %rbx      /* key = keys[t] */
    xorl    %r10d, %r10d            /* lo = 0 */
    movq    %rdi, %r11              /* hi = n */

.Lbinary_search:
    cmpq    %r11, %r10
    jge     .Lsearch_done           /* stop when lo >= hi */

    movq    %r11, %rax
    subq    %r10, %rax
    shrq    $1, %rax
    addq    %r10, %rax              /* mid = lo + (hi - lo) / 2 */

    cmpq    %rbx, (%rsi,%rax,8)
    jl      .Lvalue_less_than_key   /* sorted[mid] < key */

    movq    %rax, %r11              /* hi = mid */
    jmp     .Lbinary_search

.Lvalue_less_than_key:
    leaq    1(%rax), %r10           /* lo = mid + 1 */
    jmp     .Lbinary_search

.Lsearch_done:
    movq    %r10, (%r8,%r9,8)       /* idx[t] = lo */
    incq    %r9
    jmp     .Louter_loop

.Ldone:
    popq    %rbx
    ret
.size lower_bound, .-lower_bound

.section .note.GNU-stack,"",@progbits
