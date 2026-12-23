    .text
    .globl lower_bound
    .type lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key: binary search for the first element of sorted that is
 * not smaller than the key; store its index (or n) into idx.
 *
 * Register use inside the search:
 *   r10 = current key
 *   r11 = lo
 *   rax = hi
 *   r9  = mid
 * Only caller-saved registers are used; no stack frame is needed.
 */
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  /* no keys (spec says q >= 1) */

.Lkey_loop:
    movq    (%rcx), %r10            /* r10 = *keys */
    xorl    %r11d, %r11d            /* lo = 0 */
    movq    %rdi, %rax              /* hi = n */

.Lsearch:
    cmpq    %rax, %r11              /* lo < hi ? */
    jge     .Lstore
    leaq    (%r11,%rax), %r9        /* mid = (lo + hi) >> 1 */
    shrq    $1, %r9                 /* (lo+hi cannot overflow) */
    cmpq    %r10, (%rsi,%r9,8)      /* compare sorted[mid] with key */
    jl      .Lgo_right              /* sorted[mid] < key  -> lo = mid+1 */
    movq    %r9, %rax               /* else               -> hi = mid   */
    jmp     .Lsearch
.Lgo_right:
    leaq    1(%r9), %r11            /* lo = mid + 1 */
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)             /* *idx = lo */
    addq    $8, %rcx                /* ++keys */
    addq    $8, %r8                 /* ++idx */
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
