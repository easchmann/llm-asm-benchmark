# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram,@function

histogram:
    # Zero out hist array first
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jle     .Lzero_done

.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_loop

.Lzero_done:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax          # rax = loop index i

.Lmain_loop:
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lmain_loop

.Ldone:
    ret

.size histogram,.-histogram
