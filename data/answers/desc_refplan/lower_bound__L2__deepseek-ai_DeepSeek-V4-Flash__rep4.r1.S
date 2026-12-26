/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */
.globl lower_bound
.text

lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    testq   %rdx, %rdx
    jz      .Ldone                 /* if q == 0, return */

.Lkeyloop:
    movq    (%rcx), %r10           /* r10 = *keys */
    xorl    %r11d, %r11d           /* lo = 0 */
    movq    %rdi, %rax             /* hi = n */

.Lbinsearch:
    cmpq    %rax, %r11
    jge     .Lstore                /* lo >= hi => done */

    leaq    (%r11, %rax), %r9
    shrq    %r9                    /* mid = (lo + hi) >> 1 */

    movq    (%rsi, %r9, 8), %r9    /* load sorted[mid] */
    cmpq    %r10, %r9
    jl      .Lsetlo                /* if sorted[mid] < key: lo = mid + 1 */

    /* else: hi = mid */
    leaq    (%r11, %rax), %r9
    shrq    %r9
    movq    %r9, %rax
    jmp     .Lbinsearch

.Lsetlo:
    leaq    (%r11, %rax), %r9
    shrq    %r9
    leaq    1(%r9), %r11           /* lo = mid + 1 */
    jmp     .Lbinsearch

.Lstore:
    movq    %r11, (%r8)            /* *idx = lo */
    addq    $8, %rcx               /* keys++ */
    addq    $8, %r8                /* idx++ */
    decq    %rdx                   /* q-- */
    jnz     .Lkeyloop

.Ldone:
    ret
