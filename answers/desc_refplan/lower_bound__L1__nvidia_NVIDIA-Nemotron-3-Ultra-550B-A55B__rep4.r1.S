.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    testq   %rdx, %rdx
    jz      .Ldone

.Louter_loop:
    movq    (%rcx), %r10          /* load key */
    xorq    %r11, %r11            /* lo = 0 */
    movq    %rdi, %r9             /* hi = n */

.Lsearch_loop:
    cmpq    %r11, %r9
    jle     .Lstore_result        /* if lo >= hi, done */
    movq    %r11, %rax
    addq    %r9, %rax
    shrq    $1, %rax              /* mid = (lo + hi) >> 1 */
    cmpq    (%rsi,%rax,8), %r10   /* compare sorted[mid] with key */
    jg      .Lless_than           /* if key > sorted[mid] (i.e., sorted[mid] < key) */
    /* sorted[mid] >= key */
    movq    %rax, %r9             /* hi = mid */
    jmp     .Lsearch_loop

.Lless_than:
    leaq    1(%rax), %r11         /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lstore_result:
    movq    %r11, (%r8)           /* store result */
    addq    $8, %rcx              /* advance keys pointer */
    addq    $8, %r8               /* advance idx pointer */
    decq    %rdx
    jnz     .Louter_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
