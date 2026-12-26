# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 arguments:  n = %rdi, sorted = %rsi, q = %rdx, keys = %rcx, idx = %r8
#
# For every t in [0, q):
#     idx[t] = smallest i such that sorted[i] >= keys[t]   (n if no such index)
# i.e. the C reference loop, with runtime q and n:
#
#     long lo = 0, hi = n;
#     while (lo < hi) {
#         long mid = lo + (hi - lo) / 2;
#         if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid;
#     }
#     idx[t] = lo;
#
# Reformulated with (base, len) = (lo, hi - lo), done branch-free (cmov, no
# key-dependent jumps):
#
#     base = 0, len = n
#     while (len > 1) {
#         half = len >> 1
#         if (sorted[base + half - 1] < key) base += half
#         len -= half                       # len becomes ceil(len / 2)
#     }
#     idx = base + (sorted[base] < key)
#
# Invariants: every index < base has sorted[] < key, every index >= base + len
# has sorted[] >= key, and 0 <= base with base + len <= n.  len stays >= 1 and
# is halved each iteration, so the loop terminates with len == 1 and the
# answer is base or base + 1.  Every probed index base + half - 1 satisfies
# 0 <= base + half - 1 <= n - 1, so the loads never leave sorted[].
# n >= 1 and q >= 1 are runtime values; idx is write-only and the arrays do
# not overlap.  Only GPR instructions are used, so no CPU feature detection
# is needed.

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    movq    %rcx, %r12              # r12 = keys[] pointer (rcx is reused per query)

    .p2align 4
.Lquery:
    movq    (%r12), %rcx            # rcx = keys[t]
    xorl    %ebx, %ebx              # base = 0
    movq    %rdi, %rax              # len = n

    .p2align 4
.Linner:
    movq    %rax, %r9
    shrq    $1, %r9                 # r9 = half = len >> 1  (>= 1 since len >= 2)
    leaq    (%rbx,%r9), %r10        # r10 = base + half
    movq    -8(%rsi,%r10,8), %r11   # r11 = sorted[base + half - 1]
    cmpq    %rcx, %r11              # flags = sorted[base+half-1] - key
    cmovl   %r10, %rbx              # probed value < key: base = base + half
    subq    %r9, %rax               # len -= half   (len becomes ceil(len/2))
    cmpq    $1, %rax
    jg      .Linner                 # loop while len > 1

.Lfound:
    movq    (%rsi,%rbx,8), %r11     # r11 = sorted[base]   (0 <= base <= n-1)
    cmpq    %rcx, %r11              # flags = sorted[base] - key
    setl    %r11b                   # 1 if sorted[base] < key, else 0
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
