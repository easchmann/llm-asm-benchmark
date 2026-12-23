/* lower_bound:
 *   void lower_bound(long n, const long *sorted, long q,
 *                    const long *keys, long *idx);
 *
 *   For each key t: idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Register usage:
 *   rdi = n (constant)          rsi = sorted (constant)
 *   rdx = number of keys left   rcx = keys pointer (advances)
 *   r8  = idx pointer (advances)
 *   r10 = current key           rax = lo        r11 = hi
 *   rbx, r9 = scratch inside the binary search (rbx is callee-saved)
 *
 * The binary search is branch-free inside the loop (only the loop-edge
 * branch remains), so mispredictions are limited to the O(log n) loop
 * condition rather than every comparison.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx

        /* contract guarantees q >= 1, but be safe for q <= 0 */
        testq   %rdx, %rdx
        jle     .Lreturn

        .p2align 4
.Lnext_key:
        movq    (%rcx), %r10            /* r10 = keys[t]            */
        xorl    %eax, %eax              /* lo = 0                   */
        movq    %rdi, %r11              /* hi = n                   */
        testq   %r11, %r11              /* n <= 0 -> answer is 0    */
        jle     .Lstore

        .p2align 4
.Lsearch:
        movq    %r11, %r9               /* delta = hi - lo          */
        subq    %rax, %r9
        shrq    %r9                     /* half = delta / 2         */
        addq    %rax, %r9               /* mid  = lo + half         */

        movq    (%rsi,%r9,8), %rbx      /* x = sorted[mid]          */
        cmpq    %r10, %rbx              /* x ? key  (signed)        */
        leaq    1(%r9), %rbx            /* mid + 1  (lea keeps flags) */
        cmovlq  %rbx, %rax              /* x <  key : lo = mid + 1  */
        cmovgeq %r9, %r11               /* x >= key : hi = mid      */

        cmpq    %rax, %r11              /* while (lo < hi)          */
        jg      .Lsearch

.Lstore:
        movq    %rax, (%r8)             /* idx[t] = lo              */
        addq    $8, %rcx                /* ++keys                   */
        addq    $8, %r8                 /* ++idx                    */
        decq    %rdx                    /* --q                      */
        jne     .Lnext_key

.Lreturn:
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
