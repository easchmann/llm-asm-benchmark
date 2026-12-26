.text
.globl histogram
.type histogram, @function
histogram:
    /* Clear histogram bins: hist[b] = 0 for b = 0 .. nbins-1 */
    xorl    %eax, %eax            # bin index = 0
clear_loop:
    movq    $0, (%rcx,%rax,8)     # hist[rax] = 0
    incq    %rax
    cmpq    %rdx, %rax            # rax < nbins ?
    jne     clear_loop

    /* Count occurrences: for i = 0 .. n-1, hist[data[i]]++ */
    xorl    %eax, %eax            # data index = 0
count_loop:
    movq    (%rsi,%rax,8), %r8    # r8 = data[rax]
    incq    (%rcx,%r8,8)          # hist[r8]++
    incq    %rax
    cmpq    %rdi, %rax            # rax < n ?
    jne     count_loop

    ret
.size histogram, .-histogram
