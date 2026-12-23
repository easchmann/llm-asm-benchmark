/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 argument registers:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every query t in [0, q):
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Each query is answered with a branchless binary search; all comparisons
 * are signed, since the data are signed 64-bit integers.
 *
 *   lo = 0; len = n;
 *   while (len > 1) {
 *       half = len / 2;
 *       if (sorted[lo + half - 1] < key)
 *           lo += half;                       (cmov, no data branch)
 *       len -= half;
 *   }
 *   if (sorted[lo] < key)
 *       lo += 1;
 *   idx[t] = lo;
 *
 * Invariants kept throughout:
 *   lo <= answer <= lo + len      and      lo + len <= n
 *   - The top lo + len starts at n and never grows, so every element probed
 *     at index lo + half - 1 <= lo + len - 1 <= n - 1 lies inside the array.
 *   - If sorted[lo + half - 1] < key, all elements up to lo + half - 1 are
 *     < key, hence answer >= lo + half and the window still contains it.
 *   - Otherwise answer <= lo + half - 1, and since len - half >= half,
 *     also answer <= lo + len - half, so the shrunken window holds it.
 * When len reaches 1 the answer is lo or lo + 1; one final comparison
 * settles it.  For n >= 1 len stays >= 1 and strictly decreases, so each
 * query needs O(log n) steps.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx                        # callee-saved register
    pushq   %r12                        # callee-saved register

    testq   %rdx, %rdx                  # q == 0? (spec guarantees q >= 1; be safe)
    je      .Ldone

.Louter_loop:
    movq    (%rcx), %rax                # rax = key = keys[t]
    movq    %rdi, %r10                  # r10 = len = n
    xorl    %r9d, %r9d                  # r9  = lo  = 0

    .p2align 4
.Lsearch_loop:
    cmpq    $1, %r10                    # len <= 1 ?
    jbe     .Llast
    movq    %r10, %r11
    shrq    $1, %r11                    # r11 = half = len / 2    (half >= 1 here)
    leaq    -1(%r9,%r11), %rbx          # rbx = lo + half - 1
    movq    (%rsi,%rbx,8), %rbx         # rbx = sorted[lo + half - 1]
    cmpq    %rax, %rbx                  # sorted[lo + half - 1] < key ?
    leaq    (%r9,%r11), %r12            # r12 = lo + half         (flags kept)
    cmovl   %r12, %r9                   # if so: lo += half
    subq    %r11, %r10                  # len -= half             (always)
    jmp     .Lsearch_loop

.Llast:
    testq   %r10, %r10                  # len == 1 for n >= 1 (len == 0 only if n == 0)
    je      .Lstore
    movq    (%rsi,%r9,8), %rbx          # rbx = sorted[lo]
    cmpq    %rax, %rbx                  # sorted[lo] < key ?
    leaq    1(%r9), %r12                # r12 = lo + 1            (flags kept)
    cmovl   %r12, %r9                   # if so: answer = lo + 1

.Lstore:
    movq    %r9, (%r8)                  # idx[t] = lo
    addq    $8, %r8                     # advance idx pointer
    addq    $8, %rcx                    # advance keys pointer
    decq    %rdx                        # next query
    jne     .Louter_loop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, . - lower_bound

    .section .note.GNU-stack,"",@progbits
