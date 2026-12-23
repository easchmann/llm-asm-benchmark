.globl histogram
histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero-initialize hist[0..nbins-1]
    xorq    %rax, %rax            # bin index = 0
    xorq    %r8, %r8              # zero value
clear_loop:
    cmpq    %rdx, %rax
    jge     count_loop
    movq    %r8, (%rcx,%rax,8)    # hist[rax] = 0
    incq    %rax
    jmp     clear_loop

count_loop:
    xorq    %rax, %rax            # data index = 0
data_loop:
    cmpq    %rdi, %rax
    jge     done
    movq    (%rsi,%rax,8), %r8    # r8 = data[rax]
    incq    (%rcx,%r8,8)          # hist[r8]++
    incq    %rax
    jmp     data_loop

done:
    ret
