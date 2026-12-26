/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:  n -> %rdi, sorted -> %rsi, q -> %rdx, keys -> %rcx, idx -> %r8
 *
 * For every i in [0, q):  idx[i] = first position p in [0, n] with sorted[p] >= key,
 * or n if no such element exists.  Uses a branchless binary search per key
 * (independent comparison chains keep the pipeline busy).
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %rbx              /* rbx = keys */
    movq    %r8,  %r12              /* r12 = idx  */
    xorl    %r9d, %r9d              /* r9  = query index i = 0 */

.Louter:
    movq    (%rbx,%r9,8), %r11      /* r11 = key = keys[i]                  */
    movq    %rsi, %r14              /* r14 = p = sorted + 8*base            */
    movq    %rdi, %r15              /* r15 = len = n (current search size)  */

    /* Invariant: the answer lies in [base, base + len].
     * While len > 1:
     *     half = len / 2
     *     m    = p + half - 1            (last element of lower half)
     *     if (sorted[m] < key):  base += half ; len -= half
     *     else                :          len  = half
     * Then answer = base + (sorted[base] < key ? 1 : 0).
     */
    cmpq    $1, %r15
    jbe     .Lfin                   /* n == 1 -> skip loop */

.Linner:
    movq    %r15, %r13
    shrq    $1, %r13                /* r13 = half = len >> 1                */
    movq    %r13, %rax              /* rax = new len if we stay    = half   */
    subq    %r13, %r15              /* r15 = new len if we advance = len-half */
    cmpq    %r11, -8(%r14,%r13,8)   /* sorted[base+half-1] - key (flags)    */
    leaq    (%r14,%r13,8), %r13     /* candidate p' = p + 8*half (lea keeps flags) */
    cmovl   %r13, %r14              /* sorted[mid] < key  -> advance base   */
    cmovge  %rax, %r15              /* sorted[mid] >= key -> len = half     */
    cmpq    $1, %r15
    ja      .Linner

.Lfin:                              /* len == 1: choose between base and base+1 */
    subq    %rsi, %r14
    shrq    $3, %r14                /* r14 = base index                     */
    cmpq    %r11, (%rsi,%r14,8)     /* sorted[base] - key                   */
    leaq    1(%r14), %r13
    cmovl   %r13, %r14              /* sorted[base] < key -> base + 1       */
    movq    %r14, (%r12,%r9,8)      /* idx[i] = result                      */

    incq    %r9
    cmpq    %rdx, %r9               /* i < q ?                              */
    jb      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
