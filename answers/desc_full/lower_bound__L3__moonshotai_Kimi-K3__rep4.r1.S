/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
 *
 * For each key, binary-search the first position p in [0, n] such that
 * sorted[p] >= key (or n if none exists) and store p into idx.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone              /* nothing to do if q <= 0        */

.Louter:
    movq    (%rcx), %rax        /* %rax = key                     */
    xorq    %r9, %r9            /* %r9  = lo = 0                  */
    movq    %rdi, %r10          /* %r10 = hi = n                  */

.Linner:
    cmpq    %r9, %r10           /* computes hi - lo               */
    jbe     .Lstore             /* hi <= lo: search finished      */
    leaq    (%r9,%r10), %r11
    shrq    $1, %r11            /* %r11 = mid = (lo + hi) / 2     */
    cmpq    (%rsi,%r11,8), %rax /* computes key - sorted[mid]     */
    jg      .Lright             /* sorted[mid] < key: go right    */
    movq    %r11, %r10          /* sorted[mid] >= key: hi = mid   */
    jmp     .Linner
.Lright:
    leaq    1(%r11), %r9        /* lo = mid + 1                   */
    jmp     .Linner

.Lstore:
    movq    %r9, (%r8)          /* idx[i] = lo                    */
    addq    $8, %rcx            /* advance to next key            */
    addq    $8, %r8             /* advance to next output slot    */
    decq    %rdx
    jnz     .Louter

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
