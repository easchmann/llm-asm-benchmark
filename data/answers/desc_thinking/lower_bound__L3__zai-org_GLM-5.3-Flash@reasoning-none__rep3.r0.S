/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every query key k, finds the first index i with sorted[i] >= k
 * (i == n when no such element exists) and stores it in idx[].
 * One branchless (cmov-based) binary search per key: O(q*log n).
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4

lower_bound:
        pushq   %rbx                    /* rbx is callee-saved: save it */

        leaq    (%rcx,%rdx,8), %r9      /* r9 = keys + 8*q (one past last key) */

/*---------------- outer loop: one query per iteration ----------------*/
.Louter:
        cmpq    %r9, %rcx               /* (keys cursor) - (end) */
        jae     .Ldone                  /* all queries done */

        movq    (%rcx), %rbx            /* rbx = key */
        addq    $8, %rcx                /* advance key pointer */

        xorl    %eax, %eax              /* lo = 0 */
        movq    %rdi, %r11              /* hi = n */

/*---------------- inner loop: binary search in [lo,hi) ----------------*/
.Linner:
        cmpq    %r11, %rax              /* lo - hi */
        jae     .Lstore                 /* lo >= hi -> answer is lo */

        leaq    (%rax,%r11), %r10       /* lo + hi */
        shrq    $1, %r10                /* mid = (lo + hi) / 2 */

        cmpq    %rbx, (%rsi,%r10,8)     /* flags = sorted[mid] - key */
        leaq    1(%r10), %rdx           /* mid + 1 (lea leaves flags untouched) */

        cmovl   %rdx, %rax              /* sorted[mid] <  key -> lo = mid + 1 */
        cmovge  %r10, %r11              /* sorted[mid] >= key -> hi = mid     */

        jmp     .Linner

.Lstore:
        movq    %rax, (%r8)             /* *idx = answer */
        addq    $8, %r8                 /* advance idx pointer */
        jmp     .Louter

.Ldone:
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
