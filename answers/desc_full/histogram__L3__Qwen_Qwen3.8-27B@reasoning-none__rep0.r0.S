    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save registers we'll clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14         # r14 = n
    movq    %rsi, %r13         # r13 = data
    movq    %rdx, %r12         # r12 = nbins
    movq    %rcx, %rbx         # rbx = hist

    # Step 1: Zero out hist[0..nbins-1]
    # hist has nbins * 8 bytes
    # Use a simple loop

    lea     (%rbx, %r12, 8), %r15    # r15 = hist + nbins*8 (one past end)

.Lzero_loop:
    cmpq    %r15, %rbx
    jge     .Lzero_done
    xorq    %rax, %rax
    movq    %rax, (%rbx)
    addq    $8, %rbx
    jmp     .Lzero_loop

.Lzero_done:

    # Step 2: Count loop
    # For i = 0 to n-1:
    #   v = data[i]
    #   hist[v]++

    xorq    %r15, %r15         # r15 = i = 0

.Lcount_loop:
    cmpq    %r14, %r15
    jge     .Lcount_done

    movq    (%r13, %r15, 8), %rax    # rax = data[i]
    # rax is the value v, which is between 0 and nbins-1
    # Increment hist[v]
    # hist[v] = rbx + v*8
    movq    (%rbx, %rax, 8), %rcx    # rcx = hist[v]
    addq    $1, %rcx
    movq    %rcx, (%rbx, %rax, 8)    # hist[v] = rcx

    addq    $1, %r15
    jmp     .Lcount_loop

.Lcount_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
