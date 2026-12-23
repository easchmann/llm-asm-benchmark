/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in [0, q): idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Uses a classic binary search per query:
 *   lo = 0, hi = n
 *   while lo < hi:
 *       mid = lo + (hi - lo) / 2
 *       if sorted[mid] < key: lo = mid + 1
 *       else:                 hi = mid
 *   idx[t] = lo
 *
 * AT&T syntax, x86-64 System V ABI, GNU assembler.
 * Only caller-saved registers are used, so no prologue/epilogue is needed.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .align  16
lower_bound:
    /* rdi = n
     * rsi = sorted
     * rdx = q        (used as outer-loop countdown)
     * rcx = keys     (bumped by 8 per query)
     * r8  = idx      (bumped by 8 per query)
     * rax = hi
     * r10 = lo
     * r9  = mid
     * r11 = key
     */

.Louter:
    mov     %rdi, %rax              /* hi = n */
    xor     %r10d, %r10d            /* lo = 0 */
    mov     (%rcx), %r11            /* r11 = keys[t] */

.Lsearch:
    cmp     %rax, %r10              /* lo vs hi (both non-negative) */
    jae     .Lfound                 /* lo >= hi  ->  done */

    /* mid = lo + (hi - lo) / 2   (exact halving without overflow:
     *                             lo, hi >= 0, so hi - lo is exact,
     *                             and lo + (hi-lo)/2 <= hi)
     */
    mov     %rax, %r9
    sub     %r10, %r9
    shr     $1, %r9
    add     %r10, %r9

    cmp     %r11, (%rsi,%r9,8)      /* sorted[mid] vs key (signed compare) */
    jge     .Lset_hi
    lea     1(%r9), %r10            /* sorted[mid] < key  ->  lo = mid + 1 */
    jmp     .Lsearch
.Lset_hi:
    mov     %r9, %rax               /* sorted[mid] >= key ->  hi = mid */
    jmp     .Lsearch

.Lfound:
    mov     %r10, (%r8)             /* idx[t] = lo */
    add     $8, %rcx                /* next key */
    add     $8, %r8                 /* next output slot */
    dec     %rdx
    jnz     .Louter
    ret
.size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
