    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Save arguments in caller-saved registers
    movq    %rdi, %r11          # n
    movq    %rsi, %r10          # data
    movq    %rdx, %r9           # nbins
    movq    %rcx, %r8           # hist

    # Zero the histogram using rep stosq
    cld
    movq    %r8, %rdi           # rdi = hist
    movq    %r9, %rcx           # rcx = nbins
    xorl    %eax, %eax          # rax = 0
    rep stosq                   # for i in 0..nbins-1: hist[i] = 0

    # Main counting loop
    xorl    %eax, %eax          # i = 0
    cmpq    %r11, %rax          # if i >= n, skip
    jge     .Ldone_count
.Lcount_loop:
    movq    (%r10,%rax,8), %rcx # load data[i]
    incq    (%r8,%rcx,8)        # hist[data[i]]++
    incq    %rax                # i++
    cmpq    %r11, %rax
    jl      .Lcount_loop
.Ldone_count:
    ret
    .size histogram, .-histogram
