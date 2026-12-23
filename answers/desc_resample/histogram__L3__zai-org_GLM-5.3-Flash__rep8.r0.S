    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data (pointer)
#   rdx = nbins
#   rcx = hist (pointer)
#
# Clobbers: rax, r8 (both caller-saved). No stack usage, no calls.

histogram:
    # ---------- Zero the histogram ----------
    # hist is output-only with undefined initial contents, so every
    # bin must be initialized to 0 before counting.
    xorl    %eax, %eax              # rax = 0, loop index over bins
.Lzero_loop:
    cmpq    %rdx, %rax              # index >= nbins ?
    jae     .Lzero_done
    movq    $0, (%rcx,%rax,8)       # hist[i] = 0
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # ---------- Count occurrences ----------
    # For each element v in data, increment hist[v].
    # All values are guaranteed to be in [0, nbins-1], so no bounds
    # check is needed and no branch mispredict overhead arises there.
    xorl    %eax, %eax              # rax = 0, loop index over data
.Lcount_loop:
    cmpq    %rdi, %rax              # index >= n ?
    jae     .Lcount_done
    movq    (%rsi,%rax,8), %r8      # r8 = data[i]  (bin index)
    incq    (%rcx,%r8,8)            # hist[data[i]] += 1
    incq    %rax
    jmp     .Lcount_loop
.Lcount_done:
    ret

.size histogram, .-histogram
