# lower_bound(n, sorted, q, keys, idx)
#
#   void lower_bound(long n, const long *sorted, long q,
#                    const long *keys, long *idx);
#
# System V AMD64 ABI arguments:
#   %rdi = n       %rsi = sorted   %rdx = q
#   %rcx = keys    %r8  = idx
#
# For each key the position of the first element of sorted that is >= key
# is computed with a branchless binary search and stored into idx.
#
# Register allocation inside the loops:
#   %rdi  n           (constant)      %rsi  sorted        (constant)
#   %rcx  keys pointer  (advancing)   %r8   idx pointer   (advancing)
#   %r9   keys_end                      %r10  key
#   %r11  lo                          %rax  hi
#   %rbx  mid                         %rdx  mid + 1
#
# The binary search variant uses cmov for both updates, so the only branch
# in the inner loop is the well predicted loop back-edge.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .align  16
lower_bound:
        pushq   %rbx

        # one past the last key:  keys + q * 8  (q is consumed here)
        leaq    (%rcx,%rdx,8), %r9

        .align  16
.Lnext_key:
        movq    (%rcx), %r10            # key
        xorl    %r11d, %r11d            # lo = 0
        movq    %rdi, %rax              # hi = n
        # n >= 1, hence the loop body always executes at least once

        .align  16
.Lsearch:
        leaq    (%r11,%rax), %rbx       # lo + hi
        shrq    $1, %rbx                # mid = (lo + hi) / 2
        leaq    1(%rbx), %rdx           # mid + 1
        # flags of (sorted[mid] - key)
        cmpq    %r10, (%rsi,%rbx,8)
        cmovl   %rdx, %r11              # sorted[mid] <  key -> lo = mid + 1
        cmovge  %rbx, %rax              # sorted[mid] >= key -> hi = mid
        cmpq    %rax, %r11              # lo < hi ?
        jb      .Lsearch

        movq    %r11, (%r8)             # idx[i] = lo
        addq    $8, %rcx                # next key
        addq    $8, %r8                 # next output slot
        cmpq    %r9, %rcx               # keys != keys_end ?
        jb      .Lnext_key

        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
