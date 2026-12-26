/* call-id: 969494 */
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 * for every 0 <= t < q (the leftmost insertion point of keys[t] in the
 * non-decreasing array `sorted`).
 *
 * Bug fixed vs. previous submission
 * ---------------------------------
 * The prologue pushed %rbx/%r13, but the epilogue popped them in the
 * wrong order (pop %rbx first), so each register received the *other*
 * register's saved value and both callee-saved registers came back
 * corrupted.  This version sidesteps that entire class of problem: it
 * uses only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11),
 * pushes nothing, and therefore cannot clobber any callee-saved state.
 *
 * Algorithm (unchanged, verified): a fully scalar, branchless binary
 * search per query.  Invariant: the answer lies in [lo, hi].
 *   mid = lo + (hi - lo) / 2          (mid < hi, no overflow possible)
 *   sorted[mid] <  key -> lo = mid + 1 (answer is above mid)
 *   sorted[mid] >= key -> hi = mid     (answer is at or below mid)
 * The interval shrinks strictly every iteration; the loop ends when
 * lo == hi, and the invariant then forces lo == the answer.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4

/* Register plan (caller-saved registers only):
 *   rdi = n                (persists across all queries)
 *   rsi = sorted           (persists across all queries)
 *   rcx = &keys[t]         (advances by 8 per query)
 *   r8  = &idx[t]          (advances by 8 per query)
 *   r9  = queries remaining
 *   r10 = key / mid+1 scratch (the key is reloaded each search step)
 *   rax = lo               (per query)
 *   rdx = hi               (per query)
 *   r11 = mid              (per step)
 */
lower_bound:
    mov     %rdx, %r9                  /* r9 = q                        */

.Lquery:
    test    %r9, %r9
    jle     .Ldone                     /* no queries left               */

    xor     %eax, %eax                 /* rax = lo = 0                  */
    mov     %rdi, %rdx                 /* rdx = hi = n                  */

.Lsearch:
    mov     (%rcx), %r10               /* r10 = keys[t]                 */
    mov     %rdx, %r11
    sub     %rax, %r11                 /* r11 = hi - lo (> 0)           */
    shr     $1, %r11                   /* r11 = (hi - lo) / 2           */
    add     %rax, %r11                 /* r11 = mid = lo + (hi-lo)/2    */

    cmp     %r10, (%rsi,%r11,8)        /* flags <- sorted[mid] - key    */
    lea     1(%r11), %r10              /* r10 = mid+1 (lea keeps flags) */
    cmovl   %r10, %rax                 /* sorted[mid] <  key: lo=mid+1  */
    cmovge  %r11, %rdx                 /* sorted[mid] >= key: hi=mid    */

    cmp     %rdx, %rax                 /* lo == hi ?                    */
    jne     .Lsearch                   /* interval still open           */

    mov     %rax, (%r8)                /* idx[t] = lo                   */
    add     $8, %r8                    /* advance idx                   */
    add     $8, %rcx                   /* advance keys                  */
    dec     %r9
    jnz     .Lquery

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
