.globl histogram
.type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save arguments to callee-saved registers
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = data
    movq %rdx, %r14      # r14 = nbins
    movq %rcx, %r15      # r15 = hist

    # Zero out hist[0..nbins-1] using rep stosq
    movq %r14, %rcx      # count = nbins
    movq %r15, %rdi      # destination = hist
    xorl %eax, %eax      # value to store = 0
    rep stosq

    # Main loop: for each data[i], do hist[data[i]]++
    movq %r13, %rsi      # rsi = data pointer
    movq %r12, %rcx      # rcx = n (iteration count)

.Loop:
    movq  (%rsi), %r8            # load data[i]
    addq  $1, (%r15, %r8, 8)    # hist[data[i]] += 1
    addq  $8, %rsi              # advance data pointer
    decq  %rcx
    jnz   .Loop

    ret

.size histogram, .-histogram
