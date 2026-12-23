# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 ABI:
#   %rdi = n       (long, n >= 1)
#   %rsi = sorted  (const long*, non-decreasing, may contain duplicates)
#   %rdx = q       (long, q >= 1)
#   %rcx = keys    (const long*)
#   %r8  = idx     (long*, output)
#
# For every t in [0, q):  idx[t] = min i in [0..n] with (i == n || sorted[i] >= keys[t])
#
# Registers: %rbx is callee saved (pushed/popped), everything else used is
# caller saved.  No calls are performed, no other memory besides the three
# arrays is touched.
#
# The per-query search is a loop-unrolled-shape branchless binary search:
#   size = n;  base = 0;
#   while (size > 0) {
#       half = size >> 1;
#       if (sorted[base + half] < key) { base += half + 1; size -= half + 1; }
#       else                           {               size  = half;       }
#   }
#   idx[t] = base;
# The invariant "answer is in [base, base+size]" keeps 0 <= base+half < n for
# every access, so no out-of-bounds read can ever happen.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        .cfi_startproc
        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset 3, -16

        leaq    (%rcx,%rdx,8), %rdx          # %rdx = one past the last key

        .p2align 4
.Lnext_query:
        movq    (%rcx), %rax                 # key = keys[t]
        movq    %rsi, %r9                    # base pointer = &sorted[0]
        movq    %rdi, %r10                   # size = n

        testq   %r10, %r10
        je      .Lwrite_answer               # n == 0 -> answer 0 (robustness)

        .p2align 4
.Lsearch:
        movq    %r10, %rbx
        shrq    %rbx                         # half = size >> 1
        leaq    -1(%r10), %r11
        subq    %rbx, %r11                   # size_lo = size - half - 1

        cmpq    %rax, (%r9,%rbx,8)           # sorted[base+half] ? key   (set flags)
        movq    %rbx, %r10                   # size = half          (>= case)
        cmovlq  %r11, %r10                   # size = size_lo       (<  case)
        leaq    8(%r9,%rbx,8), %rbx          # &sorted[base+half+1]
        cmovlq  %rbx, %r9                    # base pointer += (half+1)  (< case)

        testq   %r10, %r10
        jne     .Lsearch

.Lwrite_answer:
        subq    %rsi, %r9                    # (ptr - sorted) / 8 == answer
        shrq    $3, %r9
        movq    %r9, (%r8)                   # idx[t] = answer

        addq    $8, %rcx                     # next key
        addq    $8, %r8                      # next output slot
        cmpq    %rdx, %rcx
        jne     .Lnext_query

        popq    %rbx
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
