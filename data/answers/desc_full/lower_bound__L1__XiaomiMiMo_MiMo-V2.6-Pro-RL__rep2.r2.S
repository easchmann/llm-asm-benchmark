/* ---------------------------------------------------------------
 * lower_bound -- x86-64 Linux, System V ABI
 *
 *   void lower_bound(long n, const long *sorted, long q,
 *                    const long *keys, long *idx);
 *
 *   %rdi = n        (>= 1)
 *   %rsi = sorted   (n qwords, non-decreasing, may repeat)
 *   %rdx = q        (>= 1)
 *   %rcx = keys     (q qwords)
 *   %r8  = idx      (q qwords, output only)
 *
 *   idx[t] = min{i in [0, n] : i == n || sorted[i] >= keys[t]}
 *          = number of i with sorted[i] < keys[t]
 *
 * One branchless binary search per query (signed 64-bit comparisons),
 * O(q log n) time, O(1) extra space, no calls.
 *
 * Invariant of the inner loop: 0 <= lo <= hi <= n, answer in [lo,hi].
 * While lo < hi we have mid = (lo+hi)/2 < hi <= n, so sorted[mid] is
 * always a valid element; lo = mid+1 when sorted[mid] < key, else hi = mid.
 * --------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        /* q >= 1 by the contract; the test is free and keeps q == 0 safe */
        testq   %rdx, %rdx
        jle     .Ldone

        .p2align 4
.Lquery:
        xorq    %r9, %r9            /* lo = 0                       */
        movq    %rdi, %r10          /* hi = n                       */
        movq    (%rcx), %rax        /* key = keys[t]                */

        .p2align 4
.Liter:
        leaq    (%r9,%r10), %r11    /* lo + hi  (lea keeps flags)   */
        shrq    %r11                /* mid = (lo + hi) >> 1         */
        cmpq    %rax, (%rsi,%r11,8) /* flags = sorted[mid] - key    */
        cmovge  %r11, %r10          /* sorted[mid] >= key -> hi = mid   */
        leaq    1(%r11), %r11       /* mid + 1   (lea keeps flags)  */
        cmovl   %r11, %r9           /* sorted[mid] <  key -> lo = mid+1 */
        cmpq    %r9, %r10           /* loop while lo < hi           */
        ja      .Liter

        movq    %r9, (%r8)          /* idx[t] = lo                  */
        addq    $8, %rcx            /* next key                     */
        addq    $8, %r8             /* next output slot             */
        decq    %rdx                /* queries left                 */
        jnz     .Lquery

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
