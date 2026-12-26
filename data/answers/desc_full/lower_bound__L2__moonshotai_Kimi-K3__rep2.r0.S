/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, a branchless binary search finds the first
 * position i in [0, n] with sorted[i] >= key (or n if none).
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx     /* rdx = one past last key */

.Lquery:                            /* q >= 1, so enter directly */
    movq    (%rcx), %r9             /* r9  = key */
    movq    %rsi, %r10              /* r10 = search base pointer */
    movq    %rdi, %r11              /* r11 = remaining count */

.Lsearch:                           /* invariant: answer in [base, base+count] */
    movq    %r11, %rax
    shrq    $1, %rax                /* rax = half = count / 2 */
    subq    %rax, %r11
    decq    %r11                    /* r11 = count - half - 1 */
    leaq    (%r10,%rax,8), %rbx     /* rbx = &base[half] */
    cmpq    %r9, (%rbx)             /* flags = base[half] - key */
    leaq    8(%rbx), %rbx           /* rbx = &base[half+1] (flags preserved) */
    cmovlq  %rbx, %r10              /* if base[half] <  key: base = base+half+1 */
    cmovgeq %rax, %r11              /* if base[half] >= key: count = half */
    testq   %r11, %r11
    jne     .Lsearch

    subq    %rsi, %r10              /* byte offset of insertion point */
    sarq    $3, %r10                /* convert to element index */
    movq    %r10, (%r8)             /* idx[t] = result */

    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Lquery

    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
