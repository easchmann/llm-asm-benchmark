.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    movq    %rdx, %r9              /* remaining keys */
    testq   %r9, %r9
    jle     .Ldone

.Lnext_key:
    movq    (%rcx), %r10           /* key */
    xorl    %eax, %eax             /* lo = 0 */
    movq    %rdi, %r11             /* hi = n */

.Lsearch:
    cmpq    %r11, %rax
    je      .Lstore                /* lo == hi */

    movq    %r11, %rdx
    subq    %rax, %rdx             /* hi - lo */
    shrq    $1, %rdx
    addq    %rax, %rdx             /* mid = lo + (hi - lo) / 2 */

    cmpq    %r10, (%rsi,%rdx,8)
    jge     .Lmove_hi              /* sorted[mid] >= key, signed compare */

    leaq    1(%rdx), %rax          /* lo = mid + 1 */
    jmp     .Lsearch

.Lmove_hi:
    movq    %rdx, %r11             /* hi = mid */
    jmp     .Lsearch

.Lstore:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lnext_key

.Ldone:
    ret
.size lower_bound, .-lower_bound

.section .note.GNU-stack,"",@progbits
