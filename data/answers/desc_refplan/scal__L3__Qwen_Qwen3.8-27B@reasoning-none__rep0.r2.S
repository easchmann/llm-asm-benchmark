    .globl scal
    .text

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a (double)

    # Save n in ecx for later comparison
    movl    %edi, %ecx        # ecx = n

    # Check if n is large enough for the vector loop
    # Vector loop processes 4 doubles at a time, so we need at least 4 elements
    # We want to process floor(n/4)*4 elements in the vector part
    # Let rax = n & ~3 (or n & -4)
    movl    %edi, %eax
    andl    $-4, %eax         # eax = n & -4 (end of vector part)

    # If n < 4, skip vector loop
    cmpl    $3, %eax
    jle     1f                # if n < 4, jump to scalar tail

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Set up vector loop
    # We'll iterate from 0 to (n & -4), step 4
    # Use rcx as the counter, starting at 0
    xorl    %ecx, %ecx        # ecx = 0 (current index)

    # rsi points to x[0]
    # We need to go up to n & -4 elements
    .Lvec_loop:
    vmovupd 4*(%rsi,%rcx,8), %ymm1   # load x[i..i+3] using index
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 4*(%rsi,%rcx,8)   # store back
    addl    $4, %ecx
    cmpl    %eax, %ecx
    jl      .Lvec_loop

    # After vector loop, rsi still points to x[0]
    # We need to update rsi to point to the start of the scalar tail
    # The scalar tail starts at index (n & -4)
    # So rsi = x + 8 * (n & -4)
    leaq    (%rsi,%eax,8), %rsi      # rsi = x + 8*(n & -4)

    # Scalar tail: process remaining elements
    # Number of remaining elements = n - (n & -4)
    # ecx = n & -4 (from the vector loop counter)
    # We need to process from index (n & -4) to n
    # Let's set up a counter for the scalar part
    subl    %eax, %ecx        # ecx = n - (n & -4) = number of remaining elements

    # If ecx == 0, skip scalar loop
    jz      2f

    .Lscalar_loop:
    vmulsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lscalar_loop

2:
    vzeroupper
    ret
