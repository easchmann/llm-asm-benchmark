/* ---------------------------------------------------------------------------
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query key keys[t] (0 <= t < q), find the smallest index i such
 * that sorted[i] >= keys[t] and store it in idx[t].
 *
 * Equivalent C:
 *     for (long t = 0; t < q; t++) {
 *         long lo = 0, hi = n;
 *         while (lo < hi) {
 *             long mid = lo + (hi - lo) / 2;
 *             if (sorted[mid] < keys[t])
 *                 lo = mid + 1;
 *             else
 *                 hi = mid;
 *         }
 *         idx[t] = lo;
 *     }
 *
 * GNU assembler, AT&T syntax, System V x86-64 ABI. Leaf function: it makes
 * no calls. The inner loop is branchless (cmov) so the only remaining
 * inner-loop branch is the loop-exit test.
 * Comments use C block-comment syntax, since .S files are run through the
 * C preprocessor and lines starting with the hash character would be
 * misread as preprocessor directives.
 * ------------------------------------------------------------------------- */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4

/* System V arguments: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Register usage:
 *   rbx = n            (callee-saved, kept across the whole function)
 *   r9  = t            (query index, outer loop)
 *   r10 = lo           (inner loop)
 *   rdi = hi           (rdi reused after n has been copied to rbx)
 *   r11 = key = keys[t]
 *   rax = mid          (scratch)
 *   r12 = sorted[mid]  (scratch)
 *   r13 = mid + 1      (scratch)
 */
lower_bound:
        push    %rbx
        push    %r12
        push    %r13
        mov     %rdi, %rbx              /* rbx = n */

        xor     %r9d, %r9d              /* t = 0 */
.Louter:
        cmp     %r9, %rdx               /* t - q */
        jbe     .Ldone                  /* t >= q -> finished */
        mov     (%rcx, %r9, 8), %r11    /* key = keys[t] */
        xor     %r10d, %r10d            /* lo = 0 */
        mov     %rbx, %rdi              /* hi = n */

        .p2align 4
.Linner:
        cmp     %r10, %rdi              /* hi - lo */
        jbe     .Lstore                 /* lo >= hi -> idx[t] = lo */

        mov     %rdi, %rax              /* rax = hi */
        sub     %r10, %rax              /* rax = hi - lo */
        shr     $1, %rax                /* rax = (hi - lo) / 2 */
        add     %r10, %rax              /* mid = lo + (hi - lo) / 2 */

        mov     (%rsi, %rax, 8), %r12   /* v = sorted[mid] */
        cmp     %r11, %r12              /* v - key */
        lea     1(%rax), %r13           /* mid + 1 */
        cmovl   %r13, %r10              /* v <  key -> lo = mid + 1 */
        cmovge  %rax, %rdi              /* v >= key -> hi = mid */
        jmp     .Linner

        .p2align 4
.Lstore:
        mov     %r10, (%r8, %r9, 8)     /* idx[t] = lo */
        inc     %r9                     /* t++ */
        jmp     .Louter

.Ldone:
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound
