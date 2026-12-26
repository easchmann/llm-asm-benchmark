# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   n     -> rdi
#   data  -> rsi
#   nbins -> rdx
#   hist  -> rcx
#
# Register usage:
#   rax - loop index (first over bins, then over data)
#   r8  - current data value (caller-saved, free to use)
#
# data values are guaranteed to be in [0, nbins-1], so no bounds check
# is needed when indexing hist. Both loops handle n = 1 / nbins = 1.
# Only caller-saved registers are used; nothing needs to be saved.

        .text
        .globl histogram
        .type  histogram, @function

histogram:
        # ---- Loop 1: clear hist[0 .. nbins-1] ----
        xorq    %rax, %rax              # b = 0 (index over bins)
.Lclear:
        movq    $0, (%rcx,%rax,8)       # hist[b] = 0
        incq    %rax                    # b++
        cmpq    %rdx, %rax              # b < nbins ?
        jl      .Lclear

        # ---- Loop 2: count occurrences ----
        xorq    %rax, %rax              # i = 0 (index over data)
.Lcount:
        movq    (%rsi,%rax,8), %r8      # r8 = data[i]
        incq    (%rcx,%r8,8)            # hist[data[i]]++
        incq    %rax                    # i++
        cmpq    %rdi, %rax              # i < n ?
        jl      .Lcount

        ret

        .size histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
