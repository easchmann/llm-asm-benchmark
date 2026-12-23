/* lower_bound(n, sorted, q, keys, idx)
 *
 * System V AMD64 ABI:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every i in [0, q) the smallest j in [0, n] with sorted[j] >= keys[i]
 * (j = n if there is no such element) is stored into idx[i].
 *
 * Method: one branch-free binary search per key.
 * Invariant of the inner loop: the answer for the current key lies in the
 * closed interval [lo, lo + len]; the loop stops when len == 0 and the
 * answer is lo.  All registers below hold element counts, not byte offsets.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        push    %rbx
        push    %rbp

        mov     %rdi, %rbx          /* n                                */
        mov     %rdx, %rbp          /* q = number of keys still to do   */

        test    %rbp, %rbp
        jz      .Ldone

        .p2align 4
.Lnext:
        mov     (%rcx), %r10        /* r10 = key = keys[i]              */
        add     $8, %rcx

        xor     %r9d, %r9d          /* r9  = lo  = 0                    */
        mov     %rbx, %rdi          /* rdi = len = n  -> answer in [lo, lo+len] */

        .p2align 4
.Lsearch:
        mov     %rdi, %rdx          /* rdx = len                        */
        shr     $1, %rdx            /* rdx = half = len >> 1            */
        lea     (%r9,%rdx), %rax    /* rax = mid = lo + half            */
        mov     (%rsi,%rax,8), %rax /* rax = v   = sorted[mid]          */

        lea     -1(%rdi), %r11      /* r11 = len - 1                    */
        sub     %rdx, %r11          /* r11 = len - half - 1             */
        mov     %rdx, %rdi          /* rdi = half (new len if v >= key) */

        cmp     %r10, %rax          /* v ? key                          */
        lea     1(%r9,%rdx), %rax   /* rax = mid + 1                    */
        cmovl   %rax, %r9           /* v <  key : lo  = mid + 1         */
        cmovl   %r11, %rdi          /* v <  key : len = len - half - 1  */
                                    /* v >= key : len = half            */
        test    %rdi, %rdi          /* len == 0 ?                       */
        jnz     .Lsearch

        mov     %r9, (%r8)          /* idx[i] = lo                      */
        add     $8, %r8
        dec     %rbp
        jnz     .Lnext

.Ldone:
        pop     %rbp
        pop     %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
