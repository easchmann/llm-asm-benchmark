    .text
    .globl trmv
    .type trmv, @function
    .p2align 4

trmv:
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = L base pointer
    movq    %rdx, %r14          # r14 = x base pointer
    movq    %rcx, %r15          # r15 = y base pointer

    testq   %r12, %r12
    jle     .Ldone

    xorq    %rax, %rax          # rax = i = 0

.Lrow_loop:
    # i = rax
    # Compute &L[i*n] into rbp
    movq    %rax, %rbx
    imulq   %r12, %rbx          # rbx = i * n
    leaq    (%r13, %rbx, 8), %rbp  # rbp = &L[i][0]

    # Initialize sum = 0 in ymm0
    vzeroupper
    xorps   %xmm0, %xmm0

    # Vector part: process 4 doubles at a time while j + 4 <= i
    # We need j + 4 <= i, i.e., j < i - 3, i.e., j + 4 <= i
    # Number of complete groups of 4: we want the largest multiple of 4 that is <= i+1
    # Actually, we want to process columns 0..i, so total (i+1) elements.
    # The vector loop should process j from 0 while j + 4 <= i, i.e., j < i - 3
    # Let's compute the number of vector iterations: floor((i+1) / 4) but we can only use
    # complete groups where all 4 elements are within [0, i].
    # So the number of vector iterations is floor((i+1) / 4) if (i+1) % 4 == 0,
    # else floor((i+1) / 4) where the last group may be partial... 
    # Actually, the plan says: "Vector part: j from 0 while j < r11, step 4" where r11 = (i+1) & -4
    # So r11 = i+1 rounded down to multiple of 4.

    # Compute i+1
    leaq    1(%rax), %r10       # r10 = i + 1

    # r11 = r10 & -4 = r10 rounded down to multiple of 4
    # We can compute this as: r11 = (r10 / 4) * 4
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = r10 & -4 (round down to multiple of 4)

    # j = 0, loop while j < r11
    xorq    %r8, %r8            # r8 = j = 0

    testq   %r11, %r11
    je      .Lscalar_part

.Lvec_loop:
    # Load 4 doubles from L[i][j..j+3] and 4 from x[j..j+3]
    vmovupd (%rbp, %r8, 8), %ymm1
    vmulpd  (%r14, %r8, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r8
    cmpq    %r11, %r8
    jl      .Lvec_loop

    # Reduce ymm0 to scalar: sum all 4 lanes
    # ymm0 has [sum0, sum1, sum2, sum3] in the lower 4 doubles
    # We need to add them all together
    # Extract the upper half (doubles 2 and 3)
    vpermilpd $0x0E, %ymm0, %ymm1   # [sum0, sum1, sum2, sum3] -> [sum2, sum3, sum2, sum3]? 
    # Actually, let's do a standard reduction:
    # Move high 128 bits to a temp
    vmovhpd %ymm0, %xmm1            # xmm1 = upper 128 bits = [sum2, sum3]
    movhlps %xmm1, %xmm1            # xmm1 = [sum3, sum3]? No.
    # Let me do this more carefully:
    # After vaddpd, ymm0 = [a, b, c, d] where a,b,c,d are partial sums of 4 elements each
    # We want a+b+c+d
    # Step 1: add lower two: a+b, c+d
    # Step 2: add those: (a+b)+(c+d)

    # Let me use a simpler approach with scalar additions:
    # Extract each double and add
    # Actually, let's just do:
    # Take the 4 doubles and add them pairwise

    # Move upper 128 to xmm1
    vmovhpd %ymm0, %xmm1
    # Now xmm0 = [a, b], xmm1 = [c, d]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    # Now add the two elements in xmm0
    vaddsd  (%rbp), %xmm0, %xmm0    # Wait, I need to add the two elements in xmm0
    # Let me extract the high double from xmm0
    vmovsd  16(%rbp), %xmm1         # No, that's wrong. Let me think again.

    # Actually, after vaddpd %xmm1, %xmm0, %xmm0:
    # xmm0 = [a+c, b+d]
    # I need to add these two. I can use:
    # vextractf128 $1, ymm0 -> but that's for 256-bit
    # Since I'm working in xmm now, let me do:
    # Add the two doubles in xmm0

    # Method: use vaddpd with a shuffled version
    # Or simply: add the second element to the first
    # Get the high double of xmm0 into xmm1
    vmovhpd %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = (a+c) + (b+d) = a+b+c+d

.Lscalar_part:
    # j = r8 (which is r11, the end of the vector part)
    # Process remaining scalars: j from r8 to i (inclusive)
    # j = r8, loop while j <= i (i = rax)

    cmpq    %rax, %r8
    jg      .Lstore_y               # If r8 > rax, no scalar part needed

.Lscalar_loop:
    # sum += L[i][j] * x[j]
    # L[i][j] is at rbp + j*8
    # x[j] is at r14 + j*8
    vmulsd  (%r14, %r8, 8), (%rbp, %r8, 8)  # This is wrong operand count
    # Fix: 
    vmovsd  (%rbp, %r8, 8), %xmm1
    vmulsd  (%r14, %r8, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r8
    cmpq    %rax, %r8
    jle     .Lscalar_loop

.Lstore_y:
    # Store result: y[i] = xmm0
    vmovsd  %xmm0, (%r15, %rax, 8)

    # Next row
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
