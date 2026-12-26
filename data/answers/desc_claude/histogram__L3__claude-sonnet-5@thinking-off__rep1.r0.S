    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    testq   %rdx, %rdx
    jle     .Ldone_check

    # zero out hist[0..nbins-1]
    xorq    %rax, %rax
.Lzero_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_loop

.Ldone_check:
    testq   %rdi, %rdi
    jle     .Lend

    xorq    %r8, %r8          # index i = 0
.Lcount_loop:
    movq    (%rsi,%r8,8), %r9   # value = data[i]
    incq    (%rcx,%r9,8)        # hist[value]++
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lcount_loop

.Lend:
    ret

    .size histogram, .-histogram
