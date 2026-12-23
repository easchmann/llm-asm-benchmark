/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 *   idx[t] = smallest i in [0, n] with i == n or sorted[i] >= keys[t]
 *
 * One independent binary search per key:
 *
 *   lo = 0 ; hi = n ;
 *   while (lo < hi) {
 *       mid = lo + ((hi - lo) >> 1);
 *       if (sorted[mid] < key)  lo = mid + 1;   else  hi = mid;
 *   }
 *   *idx = lo;
 *
 * Only baseline x86-64 integer instructions are used (no VEX/AVX/AVX2
 * encodings, so the code needs no SIMD feature of the CPU at all), and no
 * other function is called.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12              /* r12 = n                          */
        leaq    (%rcx,%rdx,8), %r13     /* r13 = keys + 8*q (one past end)  */

        .p2align 4
.Louter:
        cmpq    %r13, %rcx              /* all queries processed?           */
        jae     .Ldone

        movq    (%rcx), %rdx            /* rdx = key = *keys                */
        xorl    %eax, %eax              /* lo  = 0                          */
        movq    %r12, %r11              /* hi  = n                          */

        .p2align 4
.Linner:
        movq    %r11, %r9               /* r9 = hi - lo                     */
        subq    %rax, %r9
        shrq    %r9                     /* (hi - lo) >> 1                   */
        leaq    (%rax,%r9), %r9         /* r9 = mid                         */

        movq    (%rsi,%r9,8), %r10      /* r10 = sorted[mid]                */
        leaq    1(%r9), %rdi            /* rdi = mid + 1                    */

        cmpq    %rdx, %r10              /* flags: val - key                 */
        cmovl   %rdi, %rax              /* val <  key : lo = mid + 1        */
        cmovge  %r9, %r11               /* val >= key : hi = mid            */

        cmpq    %r11, %rax              /* lo < hi ?                        */
        jb      .Linner

        movq    %rax, (%r8)             /* idx[t] = lo (in [0, n])          */
        addq    $8, %rcx                /* next key                         */
        addq    $8, %r8                 /* next output slot                 */
        jmp     .Louter

.Ldone:
        popq    %r13
        popq    %r12
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
