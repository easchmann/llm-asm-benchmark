/*  void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);

    System V AMD64 ABI entry state:
        rdi = n      number of elements of "sorted"  (n >= 1)
        rsi = sorted base of a non-decreasing array of n longs
        rdx = q      number of queries               (q >= 1)
        rcx = keys   array of q query keys
        r8  = idx    array of q longs, output only

    For every key k, idx[i] = the smallest j with sorted[j] >= k,
    or n if no such element exists.

    Per key we run the classic branchless binary search on the
    half open-ish window [it, hi] (invariant: 0 <= it <= hi <= n
    and the answer always lies in [it, hi]).  The loop converges
    with it == hi == answer.

        leaq    (%rax,%r9), %r11      ; r11 = it + hi
        shrq    %r11                  ; r11 = probe = (it + hi) / 2
        cmpq    %r10, (sorted, probe) ; flags = sorted[probe] - key
        leaq    1(%r11), %rbx         ; rbx = probe + 1 (does not touch flags)
        cmovlq  %rbx, %rax            ; sorted[probe] <  key  -> it = probe + 1
        cmovgeq %r11, %r9             ; sorted[probe] >= key  -> hi = probe

    Registers:
        rax = it       r9  = hi       r10 = key
        r11 = probe    rbx = scratch
        rdi, rsi, rdx, rcx, r8 are preserved pointers/loop state
*/

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx                    /* rbx is used as scratch          */

        testq   %rdx, %rdx              /* nothing to do when q == 0       */
        jle     .Ldone

        .p2align 4
.Lnext_key:
        movq    (%rcx), %r10            /* r10 = key                       */
        xorl    %eax, %eax              /* rax = it = 0                    */
        movq    %rdi, %r9               /* r9  = hi = n                    */
        testq   %r9, %r9                /* n == 0 -> answer is 0           */
        je      .Lstore

        /* --------- binary search for the current key --------- */
        .p2align 4
.Lsearch:
        leaq    (%rax,%r9), %r11        /* r11 = it + hi                    */
        shrq    %r11                    /* r11 = probe = (it + hi) / 2      */
        cmpq    %r10, (%rsi,%r11,8)     /* flags = sorted[probe] - key      */
        leaq    1(%r11), %rbx           /* rbx = probe + 1 (flags intact)   */
        cmovlq  %rbx, %rax              /* sorted[probe] <  key: it=probe+1 */
        cmovgeq %r11, %r9               /* sorted[probe] >= key: hi=probe   */
        cmpq    %r9, %rax               /* it == hi ?                       */
        jne     .Lsearch

        /* ---------------- store result, next key -------------- */
.Lstore:
        movq    %rax, (%r8)             /* idx[k] = it                      */
        addq    $8, %rcx                /* advance keys pointer             */
        addq    $8, %r8                 /* advance idx  pointer             */
        decq    %rdx                    /* one more key processed           */
        jnz     .Lnext_key

.Ldone:
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
