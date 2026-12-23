/*
 * lower_bound - binary search for each key in a sorted array.
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 *
 * For each key t: idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }.
 * Plain scalar binary search; only caller-saved registers are used, so
 * nothing needs to be saved/restored and no stack frame is built.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* rdi = n (kept for the whole function)
         * rsi = sorted (constant base address)
         * rdx = number of keys still to process
         * rcx = running pointer into keys
         * r8  = running pointer into idx
         */
.Lkey_loop:
        testq   %rdx, %rdx
        jz      .Ldone

        movq    (%rcx), %r10            /* r10 = current key            */
        xorl    %r11d, %r11d            /* r11 = lo = 0                  */
        movq    %rdi, %rax              /* rax = hi = n                  */

.Lsearch:
        cmpq    %rax, %r11              /* while (lo < hi)               */
        jae     .Lsearch_done

        movq    %r11, %r9
        addq    %rax, %r9               /* lo + hi (no overflow: both <= n) */
        shrq    $1, %r9                 /* r9 = mid = (lo + hi) >> 1     */

        /* signed compare: sorted[mid] - key */
        cmpq    %r10, (%rsi, %r9, 8)
        jge     .Lhi_mid                /* sorted[mid] >= key -> lo... no, hi = mid */
        leaq    1(%r9), %r11            /* sorted[mid] < key -> lo = mid + 1 */
        jmp     .Lsearch

.Lhi_mid:
        movq    %r9, %rax               /* hi = mid                      */
        jmp     .Lsearch

.Lsearch_done:
        movq    %r11, (%r8)             /* idx[t] = lo                   */
        addq    $8, %rcx                /* keys++                        */
        addq    $8, %r8                 /* idx++                         */
        decq    %rdx
        jmp     .Lkey_loop

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
