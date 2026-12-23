/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI parameters:
 *   rdi = n        rsi = sorted     rdx = q
 *   rcx = keys     r8  = idx
 *
 * For every query t:  idx[t] = min { i : i == n || sorted[i] >= keys[t] }
 *
 * One classic binary search is performed per query over the half-open range
 * [lo, hi) = [0, n).  Both bounds are updated with cmov, so the search loop
 * contains a single, perfectly predicted backward branch and no taken/not-
 * taken data dependent branches in the body.
 *
 * Per the specification n >= 1 and q >= 1, so the search body is always
 * entered and the index computed for the first probe (mid = n/2) is always
 * inside the array.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %r12                    /* callee-saved register used as scratch */

        testq   %rdx, %rdx
        jle     .Lall_done              /* q == 0 -> nothing to do */

        .p2align 4
.Lnext_query:
        movq    (%rcx), %rax            /* rax = keys[t]                           */
        addq    $8, %rcx                /* keys += 1                               */
        xorl    %r9d, %r9d              /* lo   = 0                                */
        movq    %rdi, %r10              /* hi   = n                                */

        .p2align 4
.Lsearch:
        leaq    (%r9,%r10), %r11        /* r11 = lo + hi                           */
        shrq    %r11                    /* mid = (lo + hi) / 2, 0 <= mid < n       */
        cmpq    %rax, (%rsi,%r11,8)     /* flags = sorted[mid] - key               */
        leaq    1(%r11), %r12           /* r12 = mid + 1 (lea leaves flags alone)  */
        cmovl   %r12, %r9               /* sorted[mid] <  key : lo = mid + 1       */
        cmovge  %r11, %r10              /* sorted[mid] >= key : hi = mid           */
        cmpq    %r10, %r9
        jl      .Lsearch                /* while (lo < hi)                         */

        movq    %r9, (%r8)              /* idx[t] = lo                             */
        addq    $8, %r8                 /* idx += 1                                */

        decq    %rdx
        jne     .Lnext_query

.Lall_done:
        popq    %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
