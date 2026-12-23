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

        .text
        .globl histogram
        .type  histogram, @function

histogram:
        # ---- Loop 1: clear hist[0 .. nbins-1] ----
        xorl    %eax, %eax              # b = 0
.Lclear:
        movq    $0, (%rcx,%rax,8)       # hist[b] = 0
        incl    %eax                    # b++  (nbins fits in 32 bits here)
        cmpl    %edx, %eax
        jl      .Lclear

        # ---- Loop 2: count occurrences ----
        xorl    %eax, %eax              # i = 0
.Lcount:
        movq    (%rsi,%rax,8), %r8      # r8 = data[i]
        incq    (%rcx,%r8,8)            # hist[data[i]]++
        incl    %eax                    # i++
        cmpl    %edi, %eax
        jl      .Lcount

        retl

        .size histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
