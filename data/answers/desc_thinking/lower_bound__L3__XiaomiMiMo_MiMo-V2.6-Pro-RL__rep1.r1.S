/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI arguments:
 *   %rdi = n        length of the sorted array
 *   %rsi = sorted   pointer to the sorted array (non-decreasing)
 *   %rdx = q        number of keys
 *   %rcx = keys     pointer to the keys
 *   %r8  = idx      pointer to the output array
 *
 * For each key the classic lower-bound search runs:
 *
 *     lo = 0, hi = n;
 *     while (lo < hi) {
 *         mid = lo + (hi - lo) / 2;
 *         if (sorted[mid] < key) lo = mid + 1;   (signed compare!)
 *         else                   hi = mid;
 *     }
 *     idx[i] = lo;
 *
 * The body is branch free (only the loop-back and the exit jump are
 * actual branches): both updates are done with conditional moves in
 * front of the same flags produced by a single signed comparison, so
 * the search is well behaved for arbitrary keys and arbitrary
 * multiplicities, including negative values.
 *
 * %r12 and %r13 are used as scratch and are saved/restored.
 * No other function is called.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12                    /* scratch, restored on exit   */
        pushq   %r13                    /* scratch, restored on exit   */

        testq   %rdx, %rdx              /* q >= 1 by contract          */
        jz      .Ldone

        xorl    %r9d, %r9d              /* i = 0                       */

.Lkey_loop:
        movq    (%rcx,%r9,8), %rax      /* key = keys[i]               */

        xorl    %r10d, %r10d            /* lo = 0                      */
        movq    %rdi, %r11              /* hi = n  (exclusive)         */

        .p2align 3
.Lbs:                                   /* loop invariant: 0<=lo<=hi<=n */
        cmpq    %r11, %r10
        jae     .Lwrite                 /* lo >= hi -> lo is the answer */

        movq    %r11, %r12              /* mid = lo + (hi - lo) / 2    */
        subq    %r10, %r12              /*   (no signed overflow)      */
        shrq    $1, %r12
        addq    %r10, %r12
        leaq    1(%r12), %r13           /* mid + 1  (lea leaves flags) */

        cmpq    %rax, (%rsi,%r12,8)     /* flags of sorted[mid] - key  */
        cmovge  %r12, %r11              /* sorted[mid] >= key: hi=mid  */
        cmovl   %r13, %r10              /* sorted[mid] <  key: lo=mid+1*/
        jmp     .Lbs

.Lwrite:
        movq    %r10, (%r8,%r9,8)       /* idx[i] = lo                 */

        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lkey_loop

.Ldone:
        popq    %r13
        popq    %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
