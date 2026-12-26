/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For each key, store in idx the smallest i in [0, n] such that
 * i == n or sorted[i] >= key.  Scalar binary search per key.
 *
 * System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 * Only caller-saved registers are used, so nothing is saved/restored.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone                  /* q == 0: nothing to do */

.Lnext_key:
    mov     (%rcx), %r10            /* r10 = key = *keys */
    xor     %r11d, %r11d            /* r11 = lo = 0 */
    mov     %rdi, %rax              /* rax = hi = n */

.Lsearch:
    cmp     %rax, %r11              /* flags := lo - hi */
    jge     .Lstore                 /* while (lo < hi) */
    lea     (%r11,%rax), %r9        /* r9 = lo + hi            */
    shr     $1, %r9                 /* mid = (lo + hi) >> 1    */
    cmp     %r10, (%rsi,%r9,8)      /* flags := sorted[mid] - key (signed) */
    jl      .Lgo_right              /* sorted[mid] <  key -> lo = mid + 1  */
    mov     %r9, %rax               /* sorted[mid] >= key -> hi = mid      */
    jmp     .Lsearch
.Lgo_right:
    lea     1(%r9), %r11            /* lo = mid + 1 */
    jmp     .Lsearch

.Lstore:
    mov     %r11, (%r8)             /* *idx = lo */
    add     $8, %rcx                /* keys++ */
    add     $8, %r8                 /* idx++  */
    dec     %rdx                    /* --q    */
    jnz     .Lnext_key

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
