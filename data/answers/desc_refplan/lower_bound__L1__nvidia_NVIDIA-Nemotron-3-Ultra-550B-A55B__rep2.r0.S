.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = sorted (const long *)
     *   rdx = q (long)
     *   rcx = keys (const long *)
     *   r8  = idx (long *)
     *
     * Caller-saved registers used:
     *   r9  = mid index
     *   r10 = current key
     *   r11 = lo index
     *   rax = hi index (also used for return, but we don't return a value)
     *   rdi reused temporarily to hold sorted[mid]
     */

    test    %rdx, %rdx          /* q == 0? */
    jz      .Lreturn            /* not possible per spec (q>=1), but safe */

.Louter_loop:
    mov     (%rcx), %r10        /* load key */
    xor     %r11, %r11          /* lo = 0 */
    mov     %rdi, %rax          /* hi = n */

.Lsearch_loop:
    cmp     %r11, %rax          /* compare hi, lo */
    jle     .Lsearch_done       /* if hi <= lo, exit */

    mov     %r11, %r9           /* mid = lo */
    add     %rax, %r9           /* mid += hi */
    shr     $1, %r9             /* mid >>= 1 (unsigned, indices are non-negative) */

    mov     (%rsi, %r9, 8), %rdi /* load sorted[mid] into rdi (rdi free after hi init) */
    cmp     %r10, %rdi          /* compare key, sorted[mid] (flags for sorted[mid] - key) */
    jl      .Lmove_lo           /* if sorted[mid] < key (signed) */

    /* sorted[mid] >= key */
    mov     %r9, %rax           /* hi = mid */
    jmp     .Lsearch_loop

.Lmove_lo:
    /* sorted[mid] < key */
    lea     1(%r9), %r11        /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lsearch_done:
    mov     %r11, (%r8)         /* store result (lo) to idx */

    add     $8, %rcx            /* advance keys pointer */
    add     $8, %r8             /* advance idx pointer */
    dec     %rdx                /* q-- */
    jnz     .Louter_loop        /* loop while q > 0 */

.Lreturn:
    ret

.size lower_bound, .-lower_bound
