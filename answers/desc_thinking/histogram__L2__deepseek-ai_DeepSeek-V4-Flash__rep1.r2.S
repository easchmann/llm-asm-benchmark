.globl histogram
.text

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out histogram using scalar stores
    xorl %eax, %eax
    xorq %r8, %r8            # i = 0
clear_loop:
    cmpq %rdx, %r8
    jge start_counting
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp clear_loop

start_counting:
    xorq %r8, %r8            # i = 0
count_loop:
    cmpq %rdi, %r8
    jge done
    movq (%rsi,%r8,8), %r10  # data[i]
    incq (%rcx,%r10,8)       # hist[data[i]]++
    incq %r8
    jmp count_loop

done:
    ret
