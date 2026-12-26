# prefix_sum(long n, const long *a, long *out)
#
# Computes out[i] = a[0] + a[1] + ... + a[i] for i in [0, n).
#
# System V AMD64 calling convention:
#   %rdi = n        (elements, n >= 1)
#   %rsi = a        (source array, n elements of 8 bytes)
#   %rdx = out      (destination array, n elements of 8 bytes, non-overlapping)
#
# The computation is a running sum: keep an accumulator of the prefix
# sum so far, and at each position add the source element and store the
# accumulator into the destination. This is one element per iteration
# with an add latency of 1 cycle, so the loop runs at ~1 element per
# cycle, which is optimal for a strict serial prefix dependency on x86-64
# (SIMD would only help via a blocked/permute scheme that is much larger
# and is not required here).

    .text

    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # %rax = index i, starts at 0
    xorl    %eax, %eax
    # %r8  = running prefix sum accumulator, starts at 0
    xorl    %r8d, %r8d

.Lloop:
    addq    (%rsi,%rax,8), %r8      # acc += a[i]        (wrapping, two's complement)
    movq    %r8, (%rdx,%rax,8)      # out[i] = acc
    incq    %rax                    # ++i
    cmpq    %rdi, %rax              # i < n ?
    jb      .Lloop

    ret

    .size prefix_sum, .-prefix_sum

# Section type / flags for the GNU linker
    .section .note.GNU-stack,"",@progbits
