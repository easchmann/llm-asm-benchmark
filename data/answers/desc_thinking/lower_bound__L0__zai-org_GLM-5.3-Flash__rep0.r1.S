/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) */
/* System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx                  */
/* Computes, for each key keys[t], the index of the first element of sorted    */
/* that is >= keys[t] (standard binary search lower bound).                    */

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    /* Only caller-saved scratch registers are used, so nothing needs */
    /* to be preserved across the call.                              */
    xorl   %r9d, %r9d              /* r9 = t = 0 */

.Lquery_loop:
    cmpq   %rdx, %r9
    jge    .Ldone                  /* while (t < q) */

    xorl   %r10d, %r10d            /* lo = 0 */
    movq   %rdi, %r11              /* hi = n */
    movq   (%rcx,%r9,8), %rax      /* rax = keys[t] */

.Lbsearch:
    cmpq   %r11, %r10
    jge    .Lstore                 /* while (lo < hi) */

    /* mid = lo + (hi - lo) / 2 */
    movq   %r11, %r12
    subq   %r10, %r12
    shrq   $1, %r12
    addq   %r10, %r12              /* r12 = mid */

    /* if (sorted[mid] < key) lo = mid + 1; else hi = mid; */
    cmpq   %rax, (%rsi,%r12,8)
    jge    .Lhi_mid
    leaq   1(%r12), %r10           /* lo = mid + 1 */
    jmp    .Lbsearch
.Lhi_mid:
    movq   %r12, %r11              /* hi = mid */
    jmp    .Lbsearch

.Lstore:
    movq   %r10, (%r8,%r9,8)       /* idx[t] = lo */
    incq   %r9
    jmp    .Lquery_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
