.text
.globl histogram
.type histogram, @function
histogram:
    # Arguments per System V AMD64 ABI:
    # rdi = n (number of elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)

    # --- Loop 1: Clear histogram bins to zero ---
    xorq    %rax, %rax            # bin index = 0
    testq   %rdx, %rdx            # check nbins
    jle     .Lclear_done          # nbins <= 0 (should not happen per spec, but safe)
.Lclear_loop:
    movq    $0, (%rcx, %rax, 8)   # hist[rax] = 0
    incq    %rax
    cmpq    %rdx, %rax
    jne     .Lclear_loop
.Lclear_done:

    # --- Loop 2: Count occurrences ---
    xorq    %rax, %rax            # data index = 0
    testq   %rdi, %rdi            # check n
    jle     .Lcount_done          # n <= 0 (should not happen per spec)
.Lcount_loop:
    movq    (%rsi, %rax, 8), %r8  # r8 = data[rax] (value between 0 and nbins-1)
    incq    (%rcx, %r8, 8)        # hist[r8]++
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lcount_loop
.Lcount_done:

    ret
.size histogram, .-histogram
