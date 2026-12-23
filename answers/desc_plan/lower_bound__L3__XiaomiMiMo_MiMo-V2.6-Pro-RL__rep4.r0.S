/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64:
 *   n        -> %rdi
 *   sorted   -> %rsi
 *   q        -> %rdx
 *   keys     -> %rcx
 *   idx      -> %r8
 *
 * Each key is searched with a binary search over `sorted` that maintains
 *
 *      sorted[0 .. base-1]      < key     (already passed)
 *      sorted[base+len .. n-1]  >= key    (not yet examined)
 *
 * so that `base` is exactly the lower bound once `len` becomes 0.  One
 * round is
 *
 *      half  = len >> 1
 *      mid   = base + half
 *      val   = sorted[mid]
 *      if (val < key) { base = mid + 1;   len = len - half - 1; }
 *      else           {                   len = half;           }
 *
 * `len - half - 1` equals `(len-1) >> 1`, and `half` equals `len >> 1`, so
 * every round strictly shrinks `len`: at most 1 + floor(log2(n)) rounds are
 * executed per key.
 *
 * Everything is computed with registers and the three arrays are visited
 * exactly once at the element level (one 8-byte read of `sorted` per round,
 * one 8-byte read of `keys` and one 8-byte write of `idx` per key).  No
 * function calls and no stack arguments are used.
 */
        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdx, %rdx
        jle     .Ldone

        movq    %rsi, %r12             /* r12 = sorted (fixed)   */
        movq    %rcx, %r13             /* r13 = keys cursor      */
        movq    %r8,  %r14             /* r14 = idx cursor       */
        movq    %rdx, %r15             /* r15 = remaining keys   */

.Lkey_loop:
        movq    (%r13), %r9            /* r9  = key              */
        xorl    %r10d, %r10d           /* r10 = base = 0         */
        movq    %rdi, %r11             /* r11 = len  = n         */
        jmp     .Lsearch_test

.Lsearch_body:
        movq    %r11, %rax             /* len                 */
        leaq    -1(%r11), %rdx         /* len - 1             */
        shrq    %rax                   /* left  = len >> 1    */
        shrq    %rdx                   /* right = (len-1)>>1  */
        leaq    (%r10,%rax), %rcx      /* mid = base + half   */
        movq    (%r12,%rcx,8), %rsi    /* val = sorted[mid]   */
        leaq    1(%rcx), %rcx          /* mid + 1             */
        cmpq    %r9, %rsi              /* val - key (signed)  */
        cmovl   %rcx, %r10             /* val <  key: base = mid + 1 */
        cmovl   %rdx, %r11             /* val <  key: len  = right   */
        cmovge  %rax, %r11             /* val >= key: len  = left    */

.Lsearch_test:
        testq   %r11, %r11
        jne     .Lsearch_body

        movq    %r10, (%r14)           /* idx[i] = base       */
        addq    $8, %r13
        addq    $8, %r14
        decq    %r15
        jne     .Lkey_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
