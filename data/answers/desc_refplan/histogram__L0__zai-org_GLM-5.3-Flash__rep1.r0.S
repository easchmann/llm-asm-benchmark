# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
#
# Plan: scalar implementation.
#   Loop 1: clear hist[0..nbins-1]
#   Loop 2: for each element, do hist[data[i]]++
# rax = loop index, r8 = current data value, r9/r10 = loop limits (copies).
# Only caller-saved registers are used; nothing is saved.

    .text
    .globl histogram
    .p2align 4
histogram:
    movq    %rdx, %r9           # r9 = nbins (loop limit for clear loop)
    movq    %rcx, %r10          # r10 = hist base for indexed addressing

    # ---- Loop 1: clear hist ----
    xorl    %eax, %eax          # b = 0
.Lclear:
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    incq    %rax
    cmpq    %r9, %rax
    jb      .Lclear             # while b < nbins

    # ---- Loop 2: counting ----
    xorl    %eax, %eax          # i = 0
    jmp     .Lcount_check
.Lcount:
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    incq    %rax
.Lcount_check:
    cmpq    %rdi, %rax
    jb      .Lcount             # while i < n

    ret
    .size   histogram, .-histogram
