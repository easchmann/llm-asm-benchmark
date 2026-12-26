/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:
 *   %rdi = n          (number of elements in sorted)
 *   %rsi = sorted     (non-decreasing array of n longs)
 *   %rdx = q          (number of queries)
 *   %rcx = keys       (q query keys)
 *   %r8  = idx        (output: q indices)
 *
 * For each t: idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 *
 * Uses a standard binary search per query, implemented with
 * conditional moves so the inner loop is branchless.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    xor     %ebx, %ebx              /* t = 0 */

.Lquery_loop:
    mov     (%rcx), %rax            /* rax = keys[t] */
    xor     %r12d, %r12d            /* r12 = lo = 0 */
    mov     %rdi, %r13              /* r13 = hi = n */

.Lbsearch:
    cmp     %r13, %r12              /* lo >= hi ? (unsigned, both >= 0) */
    jae     .Lstore

    lea     (%r12,%r13), %r14       /* r14 = lo + hi */
    shr     $1, %r14                /* r14 = mid = (lo+hi)/2 */

    mov     (%rsi,%r14,8), %r11     /* r11 = sorted[mid] */
    cmp     %rax, %r11              /* compare sorted[mid] with key */
    lea     1(%r14), %r11           /* r11 = mid + 1 */
    cmovl   %r11, %r12              /* sorted[mid] < key -> lo = mid + 1 */
    cmovge  %r14, %r13              /* sorted[mid] >= key -> hi = mid */
    jmp     .Lbsearch

.Lstore:
    mov     %r12, (%r8,%rbx,8)      /* idx[t] = lo */
    add     $8, %rcx                /* advance keys pointer */
    inc     %rbx                    /* ++t */
    cmp     %rdx, %rbx
    jb      .Lquery_loop

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound
