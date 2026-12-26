/* call-id: 162882 */
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 * for every 0 <= t < q (standard lower bound: the leftmost insertion
 * point of keys[t] in the non-decreasing array `sorted`).
 *
 * Implementation notes
 * --------------------
 * The previous submission used a vectorized lock-step binary search with
 * a masked vpgatherqq and crashed at run time (SIGILL) as soon as the
 * vector path was exercised, i.e. the gather (its AT&T operand roles and
 * its VSIB index-register width are easy to get wrong against what gas
 * actually encodes) was the problem, together with a bug in the scalar
 * tail loop, where the LEA computing mid+1 clobbered the register that
 * held the key, so every search taking more than one iteration compared
 * against mid+1 instead of the key.  (Only n == 1 searches survived that
 * bug, which is why the 1x3 test passed.)
 *
 * This version is a straightforward, fully scalar, branchless binary
 * search (cmov based) - it uses no vector state at all, contains no
 * calls, and is written entirely with basic integer instructions, so
 * there is no dependence on subtle encodings.
 *
 * Search invariant (per query): the answer always lies in [lo, hi].
 *   mid = lo + (hi - lo) / 2          (avoids overflow, mid < hi)
 *   sorted[mid] <  key -> lo = mid + 1 (all entries <= mid are < key)
 *   sorted[mid] >= key -> hi = mid     (answer is <= mid)
 * The interval strictly shrinks every iteration; when lo == hi the
 * invariant forces lo == hi == the answer.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4

/* Register plan:
 *   rdi = n                (persists)
 *   rsi = sorted           (persists)
 *   rcx = &keys[t]         (advances by 8 per query)
 *   rdx = hi               (per query, reinitialized to n)
 *   r8  = &idx[t]          (advances by 8 per query)
 *   r9  = mid + 1 (scratch)
 *   r10 = sorted[mid] (scratch)
 *   r11 = current key      (persists for the whole search)
 *   rax = lo               (per query)
 *   rbx = mid (scratch, callee-saved -> saved)
 *   r13 = keys + q (one-past-end end pointer, callee-saved -> saved)
 */
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    push    %rbx
    push    %r13

    lea     (%rcx,%rdx,8), %r13        /* r13 = keys + q*8 (end)        */

/* ---- process one query at a time --------------------------------------- */
.Lloop:
    cmp     %r13, %rcx                 /* keys - keys_end               */
    jge     .Ldone                     /* all q queries done            */

    mov     (%rcx), %r11               /* r11 = keys[t]                 */
    xor     %eax, %eax                 /* rax = lo = 0                  */
    mov     %rdi, %rdx                 /* rdx = hi = n                  */

/* ---- branchless scalar binary search for the current key --------------- */
.Lsrch:
    mov     %rdx, %rbx                 /* rbx = hi                      */
    sub     %rax, %rbx                 /* rbx = hi - lo                 */
    shr     $1, %rbx                   /* rbx = (hi - lo) / 2           */
    add     %rax, %rbx                 /* rbx = mid = lo + (hi-lo)/2    */

    mov     (%rsi,%rbx,8), %r10        /* r10 = sorted[mid]             */
    cmp     %r11, %r10                 /* flags = sorted[mid] - key     */
    lea     1(%rbx), %r9               /* r9 = mid + 1 (leaves flags)   */
    cmovl   %r9, %rax                  /* val <  key -> lo = mid + 1    */
    cmovge  %rbx, %rdx                 /* val >= key -> hi = mid        */

    cmp     %rdx, %rax                 /* lo - hi                       */
    jne     .Lsrch                     /* loop until lo == hi           */

    mov     %rax, (%r8)                /* idx[t] = lo                   */
    add     $8, %r8                    /* advance idx                   */
    add     $8, %rcx                   /* advance keys                  */
    jmp     .Lloop

.Ldone:
    pop     %rbx
    pop     %r13
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
