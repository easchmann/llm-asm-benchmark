/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 *
 * For each query t in 0..q-1:
 *   idx[t] = smallest i in 0..n with (i == n or sorted[i] >= keys[t])
 *
 * Implemented per query as a standard half-open binary search:
 *   lo = 0, hi = n
 *   while lo < hi:
 *       mid = (lo + hi) / 2
 *       if sorted[mid] < key then lo = mid + 1, else hi = mid
 *   answer is lo.
 *
 * Callee-saved registers r12/r13 (and rbx) are saved on the stack
 * and restored before returning, as required by the ABI.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    pushq   %rbx                 /* save callee-saved registers */
    pushq   %r12
    pushq   %r13
    subq    $8, %rsp             /* re-align stack to 16 bytes */

    xorl    %r9d, %r9d           /* t = 0 */

.Lquery_loop:
    cmpq    %rdx, %r9            /* t >= q ? */
    jae     .Ldone
    movq    (%rcx,%r9,8), %r10   /* r10 = keys[t] */

    /* binary search: lo = r11 = 0, hi = r12 = n */
    xorl    %r11d, %r11d         /* lo = 0 */
    movq    %rdi, %r12           /* hi = n */

.Lbin_search:
    cmpq    %r12, %r11           /* lo >= hi ? */
    jae     .Lstore
    leaq    (%r11,%r12,1), %r13  /* mid = lo + hi */
    shrq    $1, %r13             /* mid /= 2  (both non-negative, no overflow) */
    cmpq    %r10, (%rsi,%r13,8)  /* compare sorted[mid] with keys[t] */
    jl      .Ltake_right         /* sorted[mid] < key -> search right half */
    movq    %r13, %r12           /* sorted[mid] >= key -> hi = mid */
    jmp     .Lbin_search

.Ltake_right:
    leaq    1(%r13), %r11        /* lo = mid + 1 */
    jmp     .Lbin_search

.Lstore:
    movq    %r11, (%r8,%r9,8)    /* idx[t] = lo */
    incq    %r9                  /* ++t */
    jmp     .Lquery_loop

.Ldone:
    addq    $8, %rsp             /* restore stack alignment */
    popq    %r13                 /* restore callee-saved registers */
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
