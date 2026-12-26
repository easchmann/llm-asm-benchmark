    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0
    #
    # We can use caller-saved registers freely, so no need to save any.
    # rdi = n
    # rsi = x
    # rdx = y
    # We'll use rcx as loop counter (in elements), rax for n_aligned

    # Save n and x, y pointers in callee-saved registers? 
    # Actually, per System V, rsi and rdx are caller-saved.
    # But we need them throughout the function. Let's use callee-saved regs to be safe,
    # or just be careful. The plan says "Only caller-saved registers are used".
    # But rsi and rdx are caller-saved, meaning the caller doesn't expect them to be preserved.
    # However, the function itself can use them freely as long as it doesn't need to preserve them for the caller.
    # Since we're returning in xmm0, we just need to keep x and y pointers intact.
    # Let's use r8, r9, r10 for temporary storage if needed, or just be careful with rsi, rdx.
    
    # Actually, let's follow the plan more closely:
    # - n arrives in rdi
    # - x in rsi
    # - y in rdx
    # - We'll use rcx for index i
    # - rax for n_aligned (n & -4)
    # - ymm0 for vector accumulator
    # - ymm1 for temporary

    # Compute n_aligned = n & ~3 (n & -4)
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n_aligned = (n & 3) == 0 ? n : n - (n % 4)

    # Zero the vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # rcx = 0, loop while rcx < rax
    xorl    %ecx, %ecx

1:
    cmpq    %rcx, %rax
    jge     2f

    # Load x[rcx..rcx+3] and y[rcx..rcx+3]
    # x pointer is rsi, y pointer is rdx
    # Element offset in bytes: rcx * 8
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulupd (%rdx, %rcx, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     1b

2:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 has 4 doubles: [a, b, c, d] where a is at lowest address
    # We want a + b + c + d

    # Add upper 128 bits to lower 128 bits
    # vextracthi128 is not a standard SSE/AVX instruction for ymm.
    # Let's use vpshufd or just add the two 128-bit halves.
    # Actually, we can do:
    #   movhps ymm0, xmm1  # xmm1 = upper 64 bits of ymm0 (two doubles c, d)
    # But that's for packed single. For double:
    #   vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits = [c, d]
    # Then add:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [c, d]
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [a+c, b+d]

    # Now reduce [a+c, b+d] to a single double
    # Add the two elements: (a+c) + (b+d)
    # vshufpd $0x1, %xmm0, %xmm1  # xmm1 = [b+d, b+d] (replicate high element)
    # vaddsd %xmm1, %xmm0, %xmm0
    vshufpd $0x1, %xmm0, %xmm1       # xmm1 = [b+d, b+d]
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = (a+c) + (b+d)

    # Now rcx = rax = number of elements processed in vector part
    # If rax == n, we're done. Otherwise, process remaining n - rax elements.
    
    # Scalar loop for remaining elements
    # rcx currently = rax
    # We need to go from rcx to n (rdi)
    
3:
    cmpq    %rcx, %rdi
    jge     4f

    # Load x[rcx] and y[rcx]
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  (%rdx, %rcx, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     3b

4:
    vzeroupper
    ret

    .size dot, .-dot
