# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # Zero out hist[0..nbins-1]
    xorl    %eax, %eax
    testq   %rdx, %rdx
    jle     .Lzero_done
    movq    %rcx, %r8        # r8 = hist pointer for zeroing
    movq    %rdx, %r9        # r9 = nbins count

.Lzero_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_loop

.Lzero_done:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r10, %r10        # i = 0

.Lcount_loop:
    movq    (%rsi,%r10,8), %rax   # rax = data[i]
    incq    (%rcx,%rax,8)         # hist[data[i]]++
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lcount_loop

.Ldone:
    ret
