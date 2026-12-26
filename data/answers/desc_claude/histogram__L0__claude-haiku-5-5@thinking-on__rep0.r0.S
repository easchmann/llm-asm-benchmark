# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        # Phase 1: hist[b] = 0 for b in [0, nbins)
        xorl    %r10d, %r10d            # b = 0
.Lzero_loop:
        cmpq    %rdx, %r10
        jge     .Lzero_done
        movq    $0, (%rcx,%r10,8)
        incq    %r10
        jmp     .Lzero_loop
.Lzero_done:

        # Phase 2: hist[data[i]]++ for i in [0, n)
        xorl    %r10d, %r10d            # i = 0
.Lcount_loop:
        cmpq    %rdi, %r10
        jge     .Lret
        movq    (%rsi,%r10,8), %rax     # rax = data[i]
        incq    (%rcx,%rax,8)           # hist[data[i]]++
        incq    %r10
        jmp     .Lcount_loop
.Lret:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
