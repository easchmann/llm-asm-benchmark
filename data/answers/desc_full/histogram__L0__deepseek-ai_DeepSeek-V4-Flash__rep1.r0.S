    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero-initialize the hist array
    xorl %r8d, %r8d          # loop counter b = 0
.Lzero_loop:
    cmpq %rdx, %r8           # if b >= nbins, done
    jge .Lzero_done
    movq $0, (%rcx,%r8,8)    # hist[b] = 0
    incq %r8
    jmp .Lzero_loop
.Lzero_done:

    # Count each data element
    xorl %r9d, %r9d          # loop counter i = 0
.Lcount_loop:
    cmpq %rdi, %r9           # if i >= n, done
    jge .Lcount_done
    movq (%rsi,%r9,8), %r10  # load data[i]
    incq (%rcx,%r10,8)       # hist[data[i]]++
    incq %r9
    jmp .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram
