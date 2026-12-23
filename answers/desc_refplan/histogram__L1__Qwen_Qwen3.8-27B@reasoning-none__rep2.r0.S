    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # 1. Clear hist: for b from 0 while b < nbins: hist[b] = 0
    movq    $0, %rax          # loop index b
    movq    %rdx, %r8         # r8 = nbins (save nbins for later)
    # we need to loop nbins times, each 8 bytes
    .Lclear_loop:
    testq   %rax, %rax
    cmpq    %r8, %rax
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_loop
    .Lclear_done:

    # 2. Count: for i from 0 while i < n: hist[data[i]]++
    movq    $0, %rax          # loop index i
    movq    %rdi, %r8         # r8 = n
    .Lcount_loop:
    cmpq    %r8, %rax
    jge     .Lcount_done
    movq    (%rsi,%rax,8), %r9  # r9 = data[i]
    # increment hist[r9]
    incq    (%rcx,%r9,8)
    incq    %rax
    jmp     .Lcount_loop
    .Lcount_done:

    # 3. Return
    ret
    .size histogram, .-histogram
