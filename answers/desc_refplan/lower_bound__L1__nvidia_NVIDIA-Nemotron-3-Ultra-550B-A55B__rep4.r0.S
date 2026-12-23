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
    cmpq    %r11, %r9
    jge     .Lstore_result        /* if n == 0 (not possible per constraints) */

.Lsearch_loop:
    movq    %r11, %rax
    addq    %r9, %rax
    shrq    $1, %rax              /* mid = (lo + hi) >> 1 */
    cmpq    (%rsi,%rax,8), %r10   /* compare sorted[mid] with key */
    jl      .Lless_than
    /* sorted[mid] >= key */
    movq    %rax, %r9             /* hi = mid */
    jmp     .Lcheck_loop

.Lless_than:
    leaq    1(%rax), %r11         /* lo = mid + 1 */

.Lcheck_loop:
    cmpq    %r11, %r9
    jl      .Lsearch_loop

.Lstore_result:
    movq    %r11, (%r8)           /* store result */
    addq    $8, %rcx              /* advance keys pointer */
    addq    $8, %r8               /* advance idx pointer */
    decq    %rdx
    jnz     .Louter_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
