/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64 ABI arguments:
 *   %rdi = n        length of the sorted array
 *   %rsi = sorted   pointer to the sorted array
 *   %rdx = q        number of keys
 *   %rcx = keys     pointer to the keys
 *   %r8  = idx      pointer to the output array
 *
 * For each key the classic lower-bound search is run:
 *
 *     lo = 0, hi = n;
 *     while (lo < hi) {
 *         mid = (lo + hi) / 2;
 *         if (sorted[mid] < key) lo = mid + 1;
 *         else                   hi = mid;
 *     }
 *     *idx = lo;
 *
 * The inner loop is written without data dependent branches (the two
 * updates are done with conditional moves), so only the loop-back jump
 * is ever mispredicted-free and the search latency is dominated by the
 * memory accesses.  The result is the index of the first element that is
 * not smaller than the key, or n when there is none, for arbitrary keys
 * and arbitrary multiplicities of the sorted values.
 *
 * Only %r12 (callee saved) is used as scratch and it is restored.
 * No other function is called.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12                    /* scratch, restored on exit   */

        testq   %rdx, %rdx              /* q >= 1 by contract, but be  */
        jz      .Ldone                  /* safe for q == 0             */

        xorl    %r9d, %r9d              /* i = 0                       */

.Lkey_loop:
        movq    (%rcx,%r9,8), %rax      /* key = keys[i]               */

        xorl    %r10d, %r10d            /* lo = 0                      */
        movq    %rdi, %r11              /* hi = n  (exclusive)         */

        .p2align 3
.Lbs:                                   /* branchless binary search     */
        cmpq    %r11, %r10
        jae     .Lwrite                 /* lo >= hi  ->  answer is lo   */

        leaq    (%r10,%r11), %r12       /* lo + hi   (no overflow)      */
        shrq    $1, %r12                /* mid = (lo + hi) / 2          */

        cmpq    %rax, (%rsi,%r12,8)     /* flags of sorted[mid] - key   */
        cmovaeq %r12, %r11              /* sorted[mid] >= key -> hi=mid */
        leaq    1(%r12), %r12           /* mid + 1 (leaves flags alone) */
        cmovbq  %r12, %r10              /* sorted[mid] <  key -> lo=mid+1 */

        jmp     .Lbs

.Lwrite:
        movq    %r10, (%r8,%r9,8)       /* idx[i] = lo                  */

        addq    $1, %r9
        cmpq    %rdx, %r9
        jb      .Lkey_loop

.Ldone:
        popq    %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
