    .text
    .p2align 4
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx

    /* rdx = one-past-the-end of keys */
    leaq    (%rcx,%rdx,8), %rdx

.Lnext_key:
    movq    (%rcx), %rbx        /* rbx = current key */
    xorl    %r9d, %r9d          /* r9  = low */
    movq    %rdi, %r10          /* r10 = count */

.Lsearch:
    testq   %r10, %r10
    jz      .Lfound

    movq    %r10, %rax
    shrq    $1, %rax            /* rax = count / 2 */
    leaq    (%r9,%rax), %r11    /* r11 = low + count/2 */

    cmpq    %rbx, (%rsi,%r11,8)
    jl      .Lgo_right          /* sorted[mid] < key */

    movq    %rax, %r10          /* count = count/2 */
    jmp     .Lsearch

.Lgo_right:
    leaq    1(%r11), %r9        /* low = mid + 1 */
    subq    %rax, %r10
    decq    %r10                /* count -= count/2 + 1 */
    jmp     .Lsearch

.Lfound:
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jne     .Lnext_key

    popq    %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
