/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For every key in keys[0..q), compute the index of the first element of
 * sorted[0..n) that is >= key (or n if no such element exists) and store
 * it in the corresponding slot of idx[].
 *
 * Branchless binary search per key:
 *     base = 0, len = n
 *     while (len > 1) {
 *         half = len / 2;
 *         cand = base + half;
 *         if (sorted[cand - 1] < key) base = cand;   // cmov, no branch
 *         len -= half;                               // len = ceil(len/2)
 *     }
 *     result = base + (sorted[base] < key ? 1 : 0);  // cmov, no branch
 *
 * Invariant: the answer lies in [base, base + len]; every element before
 * base is < key.  Hence on exit (len == 1) either sorted[base] >= key and
 * the answer is base, or the answer is base + 1 (== n when applicable).
 * All indices touched stay inside [0, n), so no OOB accesses occur.
 *
 * System V AMD64 args: n = %rdi, sorted = %rsi, q = %rdx, keys = %rcx,
 * idx = %r8.
 */

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    /* %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx */
    push    %rbx                         /* callee-saved reg for the key */

.Lnext_key:
    mov     (%rcx), %rbx                 /* rbx = key                     */
    add     $8, %rcx                     /* keys++                        */
    mov     %rdi, %r9                    /* r9  = len = n                 */
    xor     %r10d, %r10d                 /* r10 = base = 0                */

    /* inner loop: r9 = len, r10 = base, with base + len <= n  */
.Lsearch:
    cmp     $1, %r9
    jle     .Lfound                      /* len == 1 -> final decision    */
    mov     %r9, %rax
    shr     $1, %rax                     /* rax = half = len / 2          */
    lea     (%r10,%rax,1), %r11          /* r11 = cand = base + half      */
    cmp     -8(%rsi,%r11,8), %rbx        /* flags = key - sorted[cand-1]  */
    cmovg   %r11, %r10                   /* sorted[cand-1] < key: base = cand */
    sub     %rax, %r9                    /* len -= half                   */
    jmp     .Lsearch

.Lfound:
    cmp     (%rsi,%r10,8), %rbx          /* flags = key - sorted[base]    */
    lea     1(%r10), %r11
    cmovg   %r11, %r10                   /* sorted[base] < key: answer = base+1 */
    mov     %r10, (%r8)                  /* *idx = answer                 */
    add     $8, %r8                      /* idx++                         */
    sub     $1, %rdx                     /* q--                           */
    jne     .Lnext_key

    pop     %rbx
    ret
    .size   lower_bound, . - lower_bound

    .section .note.GNU-stack,"",@progbits
