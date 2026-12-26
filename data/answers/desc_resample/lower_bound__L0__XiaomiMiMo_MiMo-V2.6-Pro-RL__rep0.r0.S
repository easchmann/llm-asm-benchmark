/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI
 *   %rdi = n         %rsi = sorted        %rdx = q
 *   %rcx = keys      %r8  = idx
 *
 * Algorithm (binary-lifting lower bound), one independent search per key:
 *
 *   i = 0;
 *   step = greatest power of two <= n;
 *   while (step) {
 *       u = min(step, n - i);              // keeps every index in range
 *       if (sorted[i + u - 1] < key) i += u;
 *       step >>= 1;
 *   }
 *   idx[t] = i;
 *
 * Invariant before an iteration with `step = s`: the answer lies in
 * [i, min(i + 2*s - 1, n)].  Holds initially because 2*step - 1 >= n, the
 * two branches reduce the interval to one of half the size, and is preserved
 * by the clamping of `u`.  Hence exactly floor(log2(n)) + 1 probes are made,
 * which is the optimal number of look-ups in the worst case.
 *
 * Inner loop is fully branchless except for the loop back-edge.
 * No memory is read outside sorted[0..n-1], keys[0..q-1].
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp

        /* %rcx is needed as an implicit shift count register, so move the
           keys pointer out of the way first. */
        movq    %rcx, %r9              /* r9  = keys pointer                       */

        bsr     %rdi, %rcx             /* %cl = index of MSB of n (n >= 1)         */
        movl    $1, %ebx
        shlq    %cl, %rbx              /* rbx = greatest power of two <= n         */
        xorl    %eax, %eax
        testq   %rdi, %rdi
        cmovz   %eax, %ebx             /* defensive: n == 0 -> step = 0            */

        .p2align 4
.Lquery:
        movq    (%r9), %rbp            /* key = keys[t]                            */
        xorl    %r10d, %r10d           /* i = 0                                    */
        movq    %rbx, %rcx             /* step                                     */
        testq   %rcx, %rcx
        jz      .Lstore                /* only reached for the defensive n == 0    */

        .p2align 4
.Lsearch:
        movq    %rdi, %rax
        subq    %r10, %rax             /* rax = n - i   ( >= 0 )                   */
        cmpq    %rcx, %rax             /* (n - i) - step                           */
        movq    %rcx, %r11             /* r11 = step      (MOV keeps flags)        */
        cmovb   %rax, %r11             /* u = min(step, n - i)                     */

        leaq    -1(%r10,%r11,1), %rax  /* probe = i + u - 1                        */
        movq    (%rsi,%rax,8), %rax    /* val = sorted[probe]                      */

        cmpq    %rbp, %rax             /* val - key                                */
        leaq    (%r10,%r11,1), %rax    /* i + u           (LEA leaves flags alone) */
        cmovl   %rax, %r10             /* if (val < key) i += u                    */

        shrq    %rcx                   /* step >>= 1  (ZF set when step == 0)      */
        jnz     .Lsearch

.Lstore:
        movq    %r10, (%r8)            /* idx[t] = i                               */
        addq    $8, %r9                /* keys++                                   */
        addq    $8, %r8                /* idx++                                    */
        decq    %rdx
        jnz     .Lquery

        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
