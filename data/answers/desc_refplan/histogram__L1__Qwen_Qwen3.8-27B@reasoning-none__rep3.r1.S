    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save callee-saved registers we use: r12, r13, r14
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %rbp
    pushq   %r15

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
    movq    $0, 8*(%r14, %rax, 8)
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
    # Load data[i]: data[i] = *(data + i * 8)
    movq    8*(%r12, %rax, 8), %r8
    # Increment hist[data[i]]: hist[data[i]] += 1
    addq    $1, 8*(%r14, %r8, 8)
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lcount_loop

.Lskip_count:
    # Restore callee-saved registers
    popq    %r15
    popq    %rbp
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size histogram, .-histogram
