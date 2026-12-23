# histogram.S
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 arguments:
#   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
#
# Phase 1: zero hist[0..nbins-1] using SSE2 (two 64-bit lanes per store),
#          with a scalar tail for an odd nbins.
# Phase 2: for i in [0, n): hist[data[i]] += 1

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        # ---- Phase 1: hist[k] = 0 for k in [0, nbins) ----
        pxor    %xmm0, %xmm0            # xmm0 = {0, 0}
        xor     %r8, %r8                # r8 = k (element index)

.Lzero_vec:
        lea     2(%r8), %r9             # r9 = k + 2
        cmp     %rdx, %r9               # need k + 2 <= nbins
        jg      .Lzero_tail
        movups  %xmm0, (%rcx,%r8,8)    # store two zero longs
        mov     %r9, %r8
        jmp     .Lzero_vec

.Lzero_tail:
        cmp     %rdx, %r8               # at most one element left
        jge     .Lzero_done
        movq    $0, (%rcx,%r8,8)

.Lzero_done:
        # ---- Phase 2: count ----
        test    %rdi, %rdi
        jle     .Lret

        xor     %rax, %rax              # i = 0
.Lcount:
        mov     (%rsi,%rax,8), %r9      # r9 = data[i]
        addq    $1, (%rcx,%r9,8)        # hist[data[i]] += 1
        inc     %rax
        cmp     %rdi, %rax
        jl      .Lcount

.Lret:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
