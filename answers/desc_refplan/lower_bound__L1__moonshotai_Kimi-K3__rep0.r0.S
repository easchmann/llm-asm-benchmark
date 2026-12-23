/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, binary search for the first index i in [0, n] with
 * i == n or sorted[i] >= key, and store it in idx[t].
 * Only caller-saved registers are used.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    je      .Ldone

.Lkey_loop:
    mov     (%rcx), %r10            /* r10 = key */
    xor     %r11d, %r11d            /* r11 = lo = 0 */
    mov     %rdi, %rax              /* rax = hi = n */

    /* n >= 1, so lo < hi holds on first entry */
.Lbs_loop:
    lea     (%r11,%rax), %r9        /* r9 = lo + hi (no overflow) */
    shr     $1, %r9                 /* r9 = mid = (lo + hi) >> 1 */
    cmp     %r10, (%rsi,%r9,8)      /* compare sorted[mid] vs key (signed) */
    jl      .Llo_up                 /* sorted[mid] < key  -> lo = mid + 1 */
    mov     %r9, %rax               /* hi = mid */
    jmp     .Lbs_test
.Llo_up:
    lea     1(%r9), %r11            /* lo = mid + 1 */
.Lbs_test:
    cmp     %rax, %r11
    jb      .Lbs_loop               /* continue while lo < hi */

    mov     %r11, (%r8)             /* idx[t] = lo */
    add     $8, %rcx                /* next key */
    add     $8, %r8                 /* next idx slot */
    dec     %rdx
    jne     .Lkey_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
