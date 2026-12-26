/* -------------------------------------------------------------------------
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For each query t in [0, q):
 *     idx[t] = smallest i in [0, n] such that (i == n || sorted[i] >= keys[t])
 *            (i.e. the first insertion position of keys[t] into `sorted`)
 *
 * System V AMD64 argument registers:
 *     rdi = n,  rsi = sorted,  rdx = q,  rcx = keys,  r8 = idx
 *
 * Algorithm (per query, almost branch-free binary search):
 *     lo = 0, len = n                  # invariant: indices < lo hold values
 *     while (len > 1):                 #   < key, and the answer lies in
 *         half = len >> 1              #   [lo, lo + len]
 *         m    = lo + half
 *         if (sorted[m-1] < key) lo = m
 *         len -= half
 *     if (len && sorted[lo] < key) lo++   # len == 1 here (n >= 1)
 *     idx[t] = lo
 *
 * Since lo + len == n is preserved and half <= len-1, every element touched
 * by the loop (sorted[m-1], sorted[lo]) is always within bounds.
 * ------------------------------------------------------------------------- */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    mov     %rdx, %r9              # r9 = queries remaining
    test    %r9, %r9
    jz      .Lquit                 # robustness: q == 0 -> nothing to do

.Lnext_query:
    mov     (%rcx), %rdx           # rdx = key = keys[t]
    add     $8, %rcx               # advance keys pointer
    xor     %r10d, %r10d           # r10 = lo = 0
    mov     %rdi, %r11             # r11 = len = n

.Lsearch:
    test    %r11, %r11
    jz      .Lstore                # len == 0 (only possible if n == 0)
    cmp     $1, %r11
    je      .Lfinal                # len == 1: only the last test remains
    /* len >= 2 */
    mov     %r11, %rax
    shr     $1, %rax               # rax = half = len >> 1
    sub     %rax, %r11             # len -= half            (rax still = half)
    add     %r10, %rax             # rax = m = lo + half
    cmp     %rdx, -8(%rsi,%rax,8)  # flags from: sorted[m-1] - key
    cmovl   %rax, %r10             # sorted[m-1] < key  ->  lo = m
    jmp     .Lsearch

.Lfinal:
    /* len == 1, so lo == n-1 and the element access is in bounds */
    cmp     %rdx, (%rsi,%r10,8)    # flags from: sorted[lo] - key
    lea     1(%r10), %rax          # (lea does not disturb the flags)
    cmovl   %rax, %r10             # sorted[lo] < key  ->  lo += 1

.Lstore:
    mov     %r10, (%r8)            # idx[t] = lo
    add     $8, %r8                # advance idx pointer
    dec     %r9
    jnz     .Lnext_query

.Lquit:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
