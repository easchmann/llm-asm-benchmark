    .globl histogram
    .text
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Clear hist[0..nbins-1] to zero
    movq    %rdx, %r10             # r10 = nbins (preserve)
    xorq    %rax, %rax             # rax = 0, index for clearing
clear_loop:
    cmpq    %r10, %rax
    jge     clear_done
    movq    $0, 0(%rcx,%rax,8)     # hist[rax] = 0
    incq    %rax
    jmp     clear_loop
clear_done:

    # Count loop: for each element in data, increment hist[value]
    xorq    %rax, %rax             # rax = i = 0
count_loop:
    cmpq    %rdi, %rax
    jge     count_done
    movq    0(%rsi,%rax,8), %r8    # r8 = data[i]
    incq    0(%rcx,%r8,8)          # hist[r8]++
    incq    %rax
    jmp     count_loop
count_done:
    ret

    .size histogram, .-histogram
