/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key t: binary search for the first position where
 * sorted[pos] >= keys[t]; store pos into idx[t].
 * All comparisons are signed; all arithmetic is 64-bit.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* rdx = remaining number of keys (q >= 1, but guard anyway) */
        test    %rdx, %rdx
        jle     .Ldone

.Lnext_key:
        mov     (%rcx), %r10            /* r10 = keys[t]              */
        xor     %r11, %r11              /* lo = 0                     */
        mov     %rdi, %rax              /* hi = n                     */

.Lsearch:
        cmp     %rax, %r11              /* lo ? hi     (flags: lo-hi) */
        jge     .Lfound                 /* while (lo < hi)            */

        mov     %rax, %r9
        sub     %r11, %r9               /* hi - lo  ( >= 1 )          */
        shr     $1, %r9                 /* (hi - lo) / 2              */
        add     %r11, %r9               /* mid = lo + (hi-lo)/2       */

        cmp     %r10, (%rsi,%r9,8)      /* sorted[mid] ? key          */
        jge     .Lset_hi                /* sorted[mid] >= key         */

        lea     1(%r9), %r11            /* lo = mid + 1               */
        jmp     .Lsearch

.Lset_hi:
        mov     %r9, %rax               /* hi = mid                   */
        jmp     .Lsearch

.Lfound:
        mov     %r11, (%r8)             /* idx[t] = lo                */
        add     $8, %rcx                /* next key                   */
        add     $8, %r8                 /* next output slot           */
        dec     %rdx
        jnz     .Lnext_key

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
