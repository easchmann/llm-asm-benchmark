    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # We will use:
    #   rax = running sum s
    #   r8  = element index i (or use a counter)
    #   Actually, let's use a simpler loop structure.
    #   Let's keep the pointer arithmetic simple.
    #   rsi points to a, rdx points to out.
    #   We can decrement n and advance pointers.

    movq    %rdi, %rcx      # rcx = n (loop counter)
    xorq    %rax, %rax      # rax = 0 (running sum)

    .Lprefix_loop:
    cmpq    $0, %rcx
    jle     .Lprefix_done

    # Load a[i]
    movq    (%rsi), %r8     # r8 = a[i]
    
    # Add to running sum
    addq    %r8, %rax       # s += a[i]
    
    # Store to out[i]
    movq    %rax, (%rdx)    # out[i] = s
    
    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rdx
    
    # Decrement counter
    decq    %rcx
    
    jmp     .Lprefix_loop

    .Lprefix_done:
    ret

    .size prefix_sum, .-prefix_sum
