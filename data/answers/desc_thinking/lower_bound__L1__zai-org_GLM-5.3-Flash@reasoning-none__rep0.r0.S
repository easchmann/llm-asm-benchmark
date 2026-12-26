/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q):
 *     idx[t] = min { i in [0, n] : i == n  or  sorted[i] >= keys[t] }
 *
 * System V AMD64 (Linux), GNU as, AT&T syntax.
 * Argument registers on entry:
 *     %rdi = n
 *     %rsi = sorted
 *     %rdx = q
 *     %rcx = keys
 *     %r8  = idx
 *
 * Per query: branchless binary search.
 * Invariant: the answer lies in [lo, hi] (inclusive).  Compare sorted[mid]
 * with the key; if it is smaller the answer is in [mid+1, hi], otherwise
 * it is in [lo, mid].  cmov keeps the inner loop free of data-dependent
 * branches.  Loop ends when lo == hi, which is the answer.
 *
 * Register use:
 *     %rdi n (kept)      %rsi sorted (kept)     %rdx queries remaining
 *     %rcx -> keys       %r8  -> idx
 *     %rax hi            %rbx lo (callee-saved) %r10 key
 *     %r11 mid           %rbp mid+1 (callee-saved)
 *     %r9  sorted[mid]
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
        push    %rbx                    /* save callee-saved regs */
        push    %rbp

.Lnext_query:
        test    %rdx, %rdx              /* q elements processed?  */
        jle     .Ldone

        dec     %rdx                    /* one query remaining less */
        mov     (%rcx), %r10            /* key = keys[t]            */
        add     $8, %rcx
        xor     %ebx, %ebx              /* lo = 0                   */
        mov     %rdi, %rax              /* hi = n                   */

.Lsearch:
        cmp     %rax, %rbx              /* lo vs hi */
        jge     .Lstore                 /* lo >= hi -> found        */
        lea     (%rbx,%rax,1), %r11     /* mid = lo + hi            */
        shr     $1, %r11                /* mid = (lo + hi) / 2      */
        mov     (%rsi,%r11,8), %r9      /* v = sorted[mid]          */
        lea     1(%r11), %rbp           /* mid + 1                  */
        cmp     %r10, %r9               /* sorted[mid] vs key       */
        cmovl   %rbp, %rbx              /* v <  key -> lo = mid + 1 */
        cmovge  %r11, %rax              /* v >= key -> hi = mid     */
        jmp     .Lsearch

.Lstore:
        mov     %rbx, (%r8)             /* idx[t] = lo */
        add     $8, %r8
        jmp     .Lnext_query

.Ldone:
        pop     %rbp
        pop     %rbx
        ret

    .size   lower_bound, . - lower_bound

    /* mark stack as non-executable */
    .section .note.GNU-stack,"",@progbits
