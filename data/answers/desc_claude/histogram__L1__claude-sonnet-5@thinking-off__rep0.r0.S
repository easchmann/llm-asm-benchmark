# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # Zero hist array first: rcx -> hist, rdx = nbins
    xorq    %rax, %rax             # rax = 0, loop index for zeroing
    movq    %rdx, %r8              # r8 = nbins
    testq   %r8, %r8
    jle     .Lzero_done

.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lzero_loop

.Lzero_done:
    # Now loop over data
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax             # rax = i

.Lmain_loop:
    movq    (%rsi,%rax,8), %r9     # r9 = data[i]
    incq    (%rcx,%r9,8)           # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lmain_loop

.Ldone:
    ret
