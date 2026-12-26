##############################################################################
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx);
#
# System V AMD64 ABI argument registers:
#   rdi = n/rsi = sorted/rdx = q/rcx = keys/r8  = idx
#
# For every query t in [0, q):
#   idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
#          = lower_bound(sorted, sorted+n, keys[t]) - sorted
#
# Per query, a branchless binary search is performed (all comparisons are
# signed, since the data are longs):
#
#   lo = 0; len = n;
#   while (len > 1) {
#       half = len / 2;
#       if (sorted[lo + half - 1] < key) lo += half;   /* cmov, no branch */
#       len -= half;
#   }
#   if (len == 1 && sorted[lo] < key) lo += 1;
#   idx[t] = lo;
#
# The loop maintains the invariant  lo <= answer <= lo + len :
#   - if sorted[lo+half-1] < key, the answer is >= lo+half, and shrinking the
#     window to [lo+half, lo+len) keeps it inside;
#   - otherwise the answer is <= lo+half-1 <= lo+(len-half) (because
#     2*floor(len/2) <= len), so shrinking to [lo, lo+len-half) keeps it inside.
# When len == 1 the answer is lo or lo+1, decided by one final comparison.
# len stays >= 1 for n >= 1 and strictly decreases, so the search terminates
# in O(log n) steps; only in-bounds elements are referenced.
##############################################################################

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx                    # callee-saved register, will be used
    pushq   %r12                    # callee-saved register, will be used

    testq   %rdx, %rdx              # q == 0? (spec guarantees q >= 1; be safe)
    je      .Ldone

.Louter_loop:
    movq    (%rcx), %rax            # rax = key = keys[t]
    movq    %rdi, %r10              # r10 = len = n
    xorl    %r9d, %r9d              # r9  = lo  = 0

    .p2align 4
.Lsearch_loop:
    cmpq    $1, %r10                # len <= 1 ?
    jbe     .Llast
    movq    %r10, %r11
    shrq    $1, %r11                # r11 = half = len / 2   (half >= 1 here)
    leaq    -1(%r9,%r11), %rbx      # rbx = lo + half - 1
    movq    (%rsi,%rbx,8), %rbx     # rbx = sorted[lo + half - 1]
    cmpq    %rax, %rbx              # sorted[lo+half-1] < key ?
    leaq    (%r9,%r11), %r12        # r12 = lo + half        (does not touch flags)
    cmovlq  %r12, %r9               # if so: lo += half
    subq    %r11, %r10              # len -= half            (in both cases)
    jmp     .Lsearch_loop

.Llast:
    testq   %r10, %r10              # len == 0 can only happen if n == 0
    je      .Lstore
    movq    (%rsi,%r9,8), %rbx      # rbx = sorted[lo]
    cmpq    %rax, %rbx              # sorted[lo] < key ?
    leaq    1(%r9), %r12            # r12 = lo + 1           (does not touch flags)
    cmovlq  %r12, %r9               # if so: answer = lo + 1

.Lstore:
    movq    %r9, (%r8)              # idx[t] = lo
    addq    $8, %r8                 # advance idx pointer
    addq    $8, %rcx                # advance keys pointer
    decq    %rdx
    jne     .Louter_loop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, . - lower_bound

    .section .note.GNU-stack,"",@progbits
