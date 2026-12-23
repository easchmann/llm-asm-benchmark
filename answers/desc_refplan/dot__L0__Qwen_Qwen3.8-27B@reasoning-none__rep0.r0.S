    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Save registers we'll use (callee-saved)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Use rbx for n (original count)
    movq    %rdi, %rbx

    # Compute n & -4 (multiple of 4 less than or equal to n)
    andq    $-4, %rdi        # rdi = n & -4

    # Vector loop counter: rdi holds number of elements to process in vector loop
    # rsi = x, rdx = y
    # rcx = current offset in bytes (0, 32, 64, ...)

    xorl    %ecx, %ecx       # offset = 0
    vpxor   %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Vector loop: process 4 doubles at a time
1:
    cmpq    %rcx, %rdi
    jl      2f

    vmovupd (%rsi, %rcx), %ymm1
    vmulupd (%rdx, %rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rcx
    jmp     1b

2:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Add upper 128-bit to lower 128-bit
    vextracthi128 %ymm0, %ymm1      # ymm1 = [s0, s1, s2, s3] upper half? 
    # Actually vextracthi128 puts the high 128 bits into the low 128 bits of dest
    # So after vextracthi128 ymm0, ymm1: ymm1 = [s2, s3, ?, ?] (low 64 bits are s2, next 64 bits s3)
    
    # Let me redo this reduction properly:
    # ymm0 = [a, b, c, d] where a is lowest address
    # We want a+b+c+d
    
    # Step 1: add high 128 to low 128
    # vpermilps or just use vextracthi128
    vextracthi128 %ymm0, %ymm1   # ymm1 low 128 = {c, d} (the high 128 of ymm0)
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 low 128 = {a+c, b+d}, high 128 unchanged
    
    # Now reduce the two 64-bit elements in low 128 bits
    # ymm0 low 64 = a+c, next 64 = b+d
    # Shuffle or just extract
    
    # Use vpermilps or vshufpd
    vshufpd $0x1, %xmm0, %xmm1   # xmm1 = {b+d, b+d} (duplicate high element)
    vaddsd  %xmm1, %xmm0, %xmm0  # xmm0 = (a+c) + (b+d) = a+b+c+d
    
    # Scalar loop for remaining elements
    # rcx is the byte offset we've processed (multiple of 32, so 4*rcx/8 = rcx/2 elements)
    # Actually rcx is in bytes, number of elements done = rcx / 8
    # Remaining elements from rcx/8 to rbx
    
    # Convert rcx to element count
    shrq    $3, %rcx          # rcx = number of elements done in vector part
    
    # Scalar loop: process elements from rcx to rbx
3:
    cmpq    %rcx, %rbx
    jge     4f
    
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    incq    %rcx
    jmp     3b

4:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size dot, .-dot
