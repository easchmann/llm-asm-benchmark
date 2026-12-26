/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments: n = %rdi, sorted = %rsi, q = %rdx, keys = %rcx,
 * idx = %r8.  Sizes are runtime values with n >= 1 and q >= 1, the arrays do
 * not overlap, and idx is write only.
 *
 * For every t the function stores the first index i with sorted[i] >= keys[t]
 * (or n when every element is below the key), which is exactly the reference:
 *
 *     long lo = 0, hi = n;
 *     while (lo < hi) {
 *         long mid = lo + (hi - lo) / 2;
 *         if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid;
 *     }
 *     idx[t] = lo;
 *
 * Branch free reformulation with base = lo and len = hi - lo:
 *
 *     base = 0; len = n;
 *     while (len > 1) {
 *         half = len >> 1;
 *         if (sorted[base + half - 1] < key) base += half;
 *         len -= half;
 *     }
 *     idx = base + (sorted[base] < key);
 *
 * The invariant "answer lies in [base, base + len]" is kept: base grows only
 * after a probe strictly below the key at base + half - 1 (so the answer is
 * at least base + half), and after a probe at or above the key one has
 * answer <= base + half - 1 <= base + (len - half), so shrinking len by half
 * keeps the upper bound valid too (half = len >> 1 gives 2 * half <= len).
 * Therefore base + len never exceeds n, every probed index base + half - 1
 * lies in [0, n - 1], len strictly decreases (it becomes ceil(len / 2)) and
 * the loop exits with len == 1, when the answer is base or base + 1.  The
 * final signed compare of sorted[base] against the key resolves that, and
 * since len == 1 forces base <= n - 1 the final load is in bounds; a key
 * above every element yields idx = n.  Only baseline 64 bit instructions are
 * used, so no CPU feature checks are needed.  Note: this file is preprocessed
 * by cpp, so no comment starts with "#" at the beginning of a line.
 */

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    movq    %rcx, %r12              # r12 = keys pointer (rcx is reused per query)

    .p2align 4
.Lquery:
    movq    (%r12), %rcx            # rcx = keys[t]
    xorl    %ebx, %ebx              # base = 0
    movq    %rdi, %rax              # len = n   (n >= 1)

    .p2align 4
.Linner:
    movq    %rax, %r9
    shrq    $1, %r9                 # half = len >> 1, at least 1 because len > 1
    leaq    (%rbx,%r9), %r10        # r10 = base + half
    movq    -8(%rsi,%r10,8), %r11   # r11 = sorted[base + half - 1]
    cmpq    %rcx, %r11              # flags from sorted[probe] - key
    cmovl   %r10, %rbx              # probe below key: base = base + half
    subq    %r9, %rax               # len -= half, becomes ceil(len / 2)
    cmpq    $1, %rax
    jg      .Linner                 # loop while len > 1

.Lfound:
    movq    (%rsi,%rbx,8), %r11     # r11 = sorted[base], base <= n - 1 here
    cmpq    %rcx, %r11              # flags from sorted[base] - key
    setl    %r11b                   # 1 iff sorted[base] < key
    movzbl  %r11b, %r11d
    addq    %r11, %rbx              # idx = base + (sorted[base] < key)
    movq    %rbx, (%r8)             # idx[t] = idx
    addq    $8, %r8
    addq    $8, %r12
    decq    %rdx                    # one fewer query remaining
    jnz     .Lquery

    popq    %r12
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
