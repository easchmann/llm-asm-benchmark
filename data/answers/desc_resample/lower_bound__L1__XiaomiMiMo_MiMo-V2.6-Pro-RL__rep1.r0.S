/*
 * void lower_bound(long n, const long *sorted,
 *                  long q, const long *keys, long *idx);
 *
 * For every query t in [0, q):
 *     idx[t] = the smallest i in [0, n] with (i == n) || (sorted[i] >= keys[t])
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Implementation:
 *   - one branchless binary search per query key
 *   - the search is kept as "base / len" (lower bound of the current
 *     interval [base, base+len)) so every step is a comparison plus
 *     conditional moves and no data-dependent branch is needed:
 *
 *         half = len >> 1
 *         v    = sorted[base + half]
 *         if (v <  key) { base = base + half + 1; len = len - half - 1; }
 *         else          {                          len = half;         }
 *
 *     Note that len - half - 1 = ceil(len)/2 - 1 >= 0, so len never
 *     becomes negative and the interval shrinks strictly every step,
 *     hence at most ceil(log2(n+1)) iterations and the pivot index
 *     base+half is always < n, so no out-of-range access can occur.
 *   - comparisons are signed (the elements are `long`).
 *   - no other function is called; only the callee-saved registers
 *     used are pushed/popped.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r13          /* r13 = n                 */
        movq    %rsi, %r12          /* r12 = sorted            */
        movq    %rcx, %r14          /* r14 = keys              */
        movq    %r8,  %r15          /* r15 = idx               */
        movq    %rdx, %rbx          /* rbx = q                 */

        xorl    %eax, %eax          /* rax = t = 0             */

        .p2align 4
.Lquery:
        cmpq    %rbx, %rax          /* t >= q  -> done         */
        jge     .Ldone

        movq    (%r14,%rax,8), %rcx /* rcx = key = keys[t]     */

        xorl    %edx, %edx          /* rdx = base  = 0         */
        movq    %r13, %rdi          /* rdi = len   = n         */

        .p2align 4
.Lbs:
        testq   %rdi, %rdi          /* len <= 0 -> interval empty */
        jle     .Lbs_done

        movq    %rdi, %r11
        shrq    %r11                /* r11 = half = len >> 1      */
        leaq    (%rdx,%r11), %rsi   /* rsi = base + half (pivot)  */
        movq    (%r12,%rsi,8), %r8  /* r8  = sorted[pivot]        */
        leaq    1(%rsi), %r9        /* r9  = base + half + 1      */
        leaq    -1(%rdi), %r10
        subq    %r11, %r10          /* r10 = len - half - 1       */

        cmpq    %rcx, %r8           /* sorted[pivot] - key        */
        cmovl   %r9, %rdx           /* v <  key: base = pivot+1   */
        cmovl   %r10, %rdi          /* v <  key: len  = len-half-1*/
        cmovge  %r11, %rdi          /* v >= key: len  = half      */
        jmp     .Lbs

.Lbs_done:
        movq    %rdx, (%r15,%rax,8) /* idx[t] = base              */
        addq    $1, %rax            /* t++                        */
        jmp     .Lquery

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
