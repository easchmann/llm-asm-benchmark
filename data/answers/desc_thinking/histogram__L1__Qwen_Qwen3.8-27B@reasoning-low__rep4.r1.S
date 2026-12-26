.globl histogram
.type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Move arguments to caller-saved registers
    movq %rdi, %r8       # r8 = n
    movq %rsi, %r9       # r9 = data
    movq %rdx, %r10      # r10 = nbins
    movq %rcx, %r11      # r11 = hist

    # Zero out hist[0..nbins-1] using rep stosq
    movq %r11, %rdi      # destination = hist
    movq %r10, %rcx      # count = nbins
    xorl %eax, %eax      # value to store = 0
    rep stosq

    # Main loop: for each data[i], do hist[data[i]]++
    movq %r9, %rsi       # rsi = data pointer
    movq %r8, %rcx       # rcx = n (iteration count)

.Loop:
    movq  (%rsi), %r8            # load data[i]
    addq  $1, (%r11, %r8, 8)    # hist[data[i]] += 1
    addq  $8, %rsi              # advance data pointer
    decq  %rcx
    jnz   .Loop

    ret

.size histogram, .-histogram
