    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save nothing; we only use caller-saved registers.
    # Move arguments to convenient registers
    movq    %rdi, %r11      # r11 = n
    movq    %rsi, %r12      # r12 = data
    movq    %rdx, %r13      # r13 = nbins
    movq    %rcx, %r14      # r14 = hist

    # Clear hist: zero out nbins * 8 bytes
    # hist is in r14, nbins in r13
    xorq    %rax, %rax
    testq   %r13, %r13
    jle     .Lskip_clear    # nbins < 1 shouldn't happen, but just in case

.Lclear_loop:
    movq    $0, 8*(%r14, %rax, 1)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lclear_loop

.Lskip_clear:
    # Now count: for i = 0; i < n; i++
    #   idx = data[i]
    #   hist[idx]++
    # r11 = n, r12 = data, r14 = hist

    xorq    %rax, %rax
    testq   %r11, %r11
    jle     .Lskip_count

.Lcount_loop:
    # Load data[i]
    movq    (%r12, %rax, 1), %r8
    # Increment hist[data[i]]
    addq    $1, 8*(%r14, %r8, 1)
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lcount_loop

.Lskip_count:
    ret

    .size histogram, .-histogram
