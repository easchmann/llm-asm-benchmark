    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save registers we'll clobber (callee-saved: rbx, r12, r13, r14, r15)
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

    xorq    %r15, %r15         # r15 = i = 0
    movq    $0, %rax           # zero

.Lzero_loop:
    cmpq    %r12, %r15
    jge     .Lzero_done
    movq    %rax, (%rbx, %r15, 8)   # hist[i] = 0
    addq    $1, %r15
    jmp     .Lzero_loop

.Lzero_done:

    # Step 2: Count loop
    # For i = 0 to n-1:
    #   v = data[i]
    #   hist[v]++

    xorq    %r15, %r15         # r15 = i = 0
    movq    %r13, %rax         # rax = pointer to data

.Lcount_loop:
    cmpq    %r14, %r15
    jge     .Lcount_done

    movq    (%rax), %rcx       # rcx = data[i]
    # rcx is the value v, which is between 0 and nbins-1
    # Increment hist[v]
    # hist[v] = rbx + v*8
    movq    (%rbx, %rcx, 8), %r12    # r12 = hist[v]
    addq    $1, %r12
    movq    %r12, (%rbx, %rcx, 8)    # hist[v] = r12

    addq    $8, %rax           # advance data pointer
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
