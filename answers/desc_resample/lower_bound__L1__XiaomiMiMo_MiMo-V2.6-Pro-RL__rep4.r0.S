/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * for each t in [0,q):
 *      idx[t] = the smallest i in [0,n] with i == n or sorted[i] >= keys[t]
 *
 * All values compared are signed 64-bit (`long`).
 *
 * For one query the search used is the "bit lifting" form of binary search:
 *
 *      i = 0;  s = 1 << floor(log2(n))
 *      while (s) {
 *          y = i + s;  if (y > n) y = n;   // y is in [1,n], so y-1 is valid
 *          if (sorted[y - 1] < key) i = y; // i stays in [0,n]
 *          s >>= 1;
 *      }
 *      result = i;
 *
 * Since `sorted` is non-decreasing, "all elements at positions < i are
 * smaller than key" is a monotone condition, therefore the fixed number of
 * levels (floor(log2(n)) + 1) determines exactly the lower bound.
 *
 * The inner loop is branchless apart from the loop back edge, and it is
 * guaranteed not to read outside the array because of the clamp to `n`.
 *
 * Four independent queries are interleaved in the s-loop so that the cache
 * misses of one query can overlap with those of the other three.  Remaining
 * (q % 4) queries are processed with a single-query loop afterwards.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = n   rsi = sorted   rdx = q   rcx = keys   r8 = idx */

        bsrq    %rdi, %rax          /* rax = floor(log2(n))          */
        xorl    %r15d, %r15d
        btsq    %rax, %r15          /* r15 = s0 = 1 << floor(log2(n))*/

.Lgroup:
        cmpq    $4, %rdx
        jb      .Ltail

        xorl    %r10d, %r10d        /* i0 = 0 */
        xorl    %r11d, %r11d        /* i1 = 0 */
        xorl    %r12d, %r12d        /* i2 = 0 */
        xorl    %r13d, %r13d        /* i3 = 0 */
        movq    %r15, %r9           /* s = s0 */

.Llevels:
        /* ---- query 0 ---- */
        leaq    (%r10,%r9), %r14    /* y = i + s                       */
        cmpq    %rdi, %r14
        cmovaq  %rdi, %r14          /* y = min(y, n), y in [1,n]       */
        movq    (%rcx), %rax        /* key0                            */
        cmpq    %rax, -8(%rsi,%r14,8)   /* sorted[y-1] - key0         */
        cmovlq  %r14, %r10          /* sorted[y-1] < key0 ? i = y : i */

        /* ---- query 1 ---- */
        leaq    (%r11,%r9), %r14
        cmpq    %rdi, %r14
        cmovaq  %rdi, %r14
        movq    8(%rcx), %rax
        cmpq    %rax, -8(%rsi,%r14,8)
        cmovlq  %r14, %r11

        /* ---- query 2 ---- */
        leaq    (%r12,%r9), %r14
        cmpq    %rdi, %r14
        cmovaq  %rdi, %r14
        movq    16(%rcx), %rax
        cmpq    %rax, -8(%rsi,%r14,8)
        cmovlq  %r14, %r12

        /* ---- query 3 ---- */
        leaq    (%r13,%r9), %r14
        cmpq    %rdi, %r14
        cmovaq  %rdi, %r14
        movq    24(%rcx), %rax
        cmpq    %rax, -8(%rsi,%r14,8)
        cmovlq  %r14, %r13

        shrq    $1, %r9             /* s >>= 1 */
        jnz     .Llevels

        movq    %r10, (%r8)
        movq    %r11, 8(%r8)
        movq    %r12, 16(%r8)
        movq    %r13, 24(%r8)

        addq    $32, %rcx           /* keys += 4 */
        addq    $32, %r8            /* idx  += 4 */
        subq    $4, %rdx            /* q -= 4    */
        jmp     .Lgroup

        /* ---- remaining queries, one at a time ---- */
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

.Ltail_loop:
        xorl    %r10d, %r10d        /* i = 0      */
        movq    %r15, %r9           /* s = s0     */
        movq    (%rcx), %rax        /* key        */

.Ltail_levels:
        leaq    (%r10,%r9), %r14    /* y = i + s  */
        cmpq    %rdi, %r14
        cmovaq  %rdi, %r14          /* y = min(y, n) */
        cmpq    %rax, -8(%rsi,%r14,8)   /* sorted[y-1] - key */
        cmovlq  %r14, %r10
        shrq    $1, %r9
        jnz     .Ltail_levels

        movq    %r10, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltail_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
