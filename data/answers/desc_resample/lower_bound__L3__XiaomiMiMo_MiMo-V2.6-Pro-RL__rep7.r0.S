/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * For every i in [0,q) the routine stores into idx[i] the first position j in
 * [0,n) with sorted[j] >= keys[i], or n if no such element exists.
 *
 * Algorithm: a branchless binary search per key  ->  O(q * log n) time,
 * O(1) extra space, no calls, no SIMD state clobbering.
 *
 * Register allocation:
 *     %r12  n                                   (only callee-saved reg used)
 *     %r10  sorted
 *     %r11  q  (number of keys still to do)
 *     %rcx  keys     (advancing pointer, starts in its argument register)
 *     %rdx  idx      (advancing pointer, starts in its argument register)
 *     %rdi  current key
 *     %rsi  lo  (inclusive lower bound of the answer interval)
 *     %rax  hi  (exclusive upper bound of the answer interval)
 *     %r8   mid  /  scratch
 *     %r9              scratch
 *
 * Invariant of the inner loop:  0 <= lo <= hi <= n, and the answer lies in
 * [lo,hi).  Since mid = (lo+hi)>>1 is in [lo,hi-1], every iteration either
 * raises lo or lowers hi, so lo == hi terminates the loop with the answer.
 * The 64-bit shift is *unsigned*, hence lo+hi may never overflow (lo,hi <= n
 * and n < 2^63).
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12
        movq    %rdi, %r12              /* %r12 = n                       */
        movq    %rsi, %r10              /* %r10 = sorted                  */
        movq    %rdx, %r11              /* %r11 = q                       */
        /* %rcx = keys and %r8 = idx are already where we want them       */

        testq   %r11, %r11
        jz      .Ldone

/* --------------------------------------------------------------------- */
        .p2align 4
.Lquery:
        movq    (%rcx), %rdi            /* key = keys[i]                  */
        addq    $8, %rcx                /* advance the key pointer        */

        xorl    %esi, %esi              /* lo = 0                         */
        movq    %r12, %rax              /* hi = n                         */

        /* n >= 1, so lo != hi and the loop is entered at least once.
           The test only guards against a pathological n == 0.           */
        cmpq    %rax, %rsi
        je      .Lstore

        .p2align 4
.Lstep:                             
        leaq    (%rsi,%rax), %r8        /* lo + hi                        */
        shrq    $1, %r8                 /* mid = (lo + hi) >> 1           */
        leaq    1(%r8), %r9             /* mid + 1                        */
        cmpq    %rdi, (%r10,%r8,8)      /* flags = sorted[mid] - key      */
        cmovl   %r9, %rsi               /* sorted[mid] <  key -> lo = mid+1 */
        cmovge  %r8, %rax               /* sorted[mid] >= key -> hi = mid   */
        cmpq    %rax, %rsi              /* while (lo != hi)               */
        jne     .Lstep

.Lstore:
        movq    %rsi, (%rdx)            /* idx[i] = lo                    */
        addq    $8, %rdx                /* advance the output pointer     */

        decq    %r11
        jnz     .Lquery
/* --------------------------------------------------------------------- */

.Ldone:
        popq    %r12
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack, "", @progbits
