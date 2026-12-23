/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, binary-search the first position p in [0, n] such that
 * sorted[p] >= key (or n if none) and store p in idx.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    rdx, rdx
    jle     .Ldone

.Louter:
    mov     rax, [rcx]          /* rax = key                    */
    xor     r9d, r9d            /* r9  = lo = 0                 */
    mov     r10, rdi            /* r10 = hi = n                 */

.Linner:
    cmp     r9, r10
    jae     .Lstore             /* lo >= hi: search finished    */
    lea     r11, [r9 + r10]
    shr     r11, 1              /* r11 = mid = (lo + hi) / 2    */
    cmp     rax, [rsi + r11*8]
    jg      .Lright             /* sorted[mid] < key            */
    mov     r10, r11            /* sorted[mid] >= key: hi = mid */
    jmp     .Linner
.Lright:
    lea     r9, [r11 + 1]       /* lo = mid + 1                 */
    jmp     .Linner

.Lstore:
    mov     [r8], r9            /* idx[i] = lo                  */
    add     rcx, 8              /* next key                     */
    add     r8, 8               /* next output slot             */
    dec     rdx
    jnz     .Louter

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
