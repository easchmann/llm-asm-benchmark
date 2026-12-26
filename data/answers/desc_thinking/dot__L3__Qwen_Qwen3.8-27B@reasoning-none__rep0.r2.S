    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return in xmm0

    # Save registers we'll clobber
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Set up pointers
    mov     %rsi, %r12      # r12 = x pointer
    mov     %rdx, %r13      # r13 = y pointer
    mov     %rdi, %r14      # r14 = n (count)

    # Initialize accumulator to zero
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0 + i*0.0i

    # Main loop: process 2 doubles at a time when possible
    # Check if n >= 2
.Lalign:
    cmp     $2, %r14
    jl      .Ltail

.Lmain:
    # Load 2 doubles from x and y
    movupd  (%r12), %xmm1   # xmm1 = x[i], x[i+1]
    movupd  (%r13), %xmm2   # xmm2 = y[i], y[i+1]

    # Multiply and add
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    # Update pointers and count
    addq    $16, %r12
    addq    $16, %r13
    subq    $2, %r14

    # Check if we can do another pair
    cmp     $2, %r14
    jge     .Lmain

    # Tail: process remaining 1 element if any
.Ltail:
    cmp     $1, %r14
    jl      .Ldone

    # Process 1 remaining element
    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    # Add just the low element
    addsd   %xmm1, %xmm0

.Ldone:
    # Now we have the sum of two doubles in xmm0 (low and high)
    # We need to add them together to get the final scalar result
    # Extract the high double and add it to the low double
    # Use movhpd to move high double to low double of xmm1
    # Then add

    # Move high double of xmm0 to xmm1 (scalar)
    # movhpd src, dst - moves high double from src to low double of dst
    # We need xmm1 = high double of xmm0
    # But movhpd moves from src to dst's low. So we do:
    # Actually, let's use a different approach:
    # Use unpackhpd to get high doubles into a register
    # Or simply: use pshufd to permute, then addsd
    
    # Simpler: use movhpd to copy high double of xmm0 into xmm1
    # movhpd xmm0, xmm1  -> xmm1 gets high double of xmm0 in its low double
    # But that's not right. movhpd moves high double from src to dst.
    # So: movhpd %xmm0, %xmm1 puts high double of xmm0 into low double of xmm1
    
    # Wait, let me reconsider. Let's use:
    # Extract high double and add
    # Use unpckhpd with zero
    xorpd   %xmm1, %xmm1
    unpckhpd %xmm0, %xmm1  # xmm1 = [0, high(xmm0)]? No, unpckhpd interlaces high doubles
    # Actually unpckhpd xmm0, xmm1: xmm1 = [high(xmm0), high(xmm1)] since xmm1 was 0
    # So xmm1 = [high(xmm0), 0]
    
    # Hmm, this is getting complicated. Let me just use a simpler method:
    # Add the two halves
    # Use haddpd? No, that's SSE3
    
    # Let's just use:
    # movhpd to get high double into a temp, then addsd
    # The correct way:
    # Save low double, then get high double, add
    
    # Alternative: use pshufd
    # pshufd %xmm0, %xmm1 with imm=0x88 swaps the two doubles
    # So xmm1 = [high(xmm0), low(xmm0)]
    # Then addsd %xmm1, %xmm0 adds the low of xmm1 (which is high of original) to low of xmm0
    
    pshufd  $0x88, %xmm0, %xmm1  # xmm1 = [high(xmm0), low(xmm0)]
    addsd   %xmm1, %xmm0         # xmm0 low = low(xmm0) + high(xmm0)

    # Result is in xmm0
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   dot, .-dot
