.globl histogram
.text

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data pointer
    #   rdx = nbins
    #   rcx = hist pointer

    # Zero out the histogram array
    xorl    %eax, %eax
    testq   %rdx, %rdx
    jle     .Ldone               # if nbins <= 0, nothing to do

.Lzero_hist:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_hist

    # Main counting loop
    xorl    %eax, %eax           # i = 0
    testq   %rdi, %rdi
    jle     .Ldone               # if n <= 0, done

.Lloop:
    movq    (%rsi,%rax,8), %r8   # value = data[i]
    incq    (%rcx,%r8,8)         # hist[value]++
    incq    %rax                 # i++
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
