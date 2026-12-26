/* void lower_bound(long n, const long *sorted, long q,
/*                  const long *keys, long *idx)
 *
 * System V AMD64:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Register use (all caller-saved, nothing spilled):
 *   rdi = n            rsi = sorted base
 *   rdx = keys left    rcx = current key pointer
 *   r8  = current idx pointer
 *   r10 = current key  r11 = lo   rax = hi   r9 = mid
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  /* nothing to do if q <= 0 */

.Lnext_key:
    movq    (%rcx), %r10            /* r10 = *keys */
    xorl    %r11d, %r11d            /* lo = 0 */
    movq    %rdi, %rax              /* hi = n */

    /* Invariant: answer is in [lo, hi).  n >= 1, so lo < hi holds
       on first entry and the loop can run as a do-while. */
.Lsearch:
    leaq    (%r11,%rax), %r9        /* lo + hi */
    shrq    $1, %r9                 /* mid = (lo + hi) >> 1 */
    cmpq    %r10, (%rsi,%r9,8)      /* compare sorted[mid] with key (signed) */
    jl      .Lgo_right              /* sorted[mid] <  key -> search right half */
    movq    %r9, %rax               /* sorted[mid] >= key -> hi = mid */
    jmp     .Ltest
.Lgo_right:
    leaq    1(%r9), %r11            /* lo = mid + 1 */
.Ltest:
    cmpq    %rax, %r11
    jl      .Lsearch                /* continue while lo < hi */

    movq    %r11, (%r8)             /* *idx = lo */
    addq    $8, %rcx                /* advance keys pointer */
    addq    $8, %r8                 /* advance idx pointer */
    decq    %rdx
    jnz     .Lnext_key

.Ldone:
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
