    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0

    # Compute rax = n & -4 (round down to multiple of 4)
    mov     rax, rdi
    and     rax, -4

    # Clear accumulator
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    # rcx is the iteration counter (0 to rax-1)
    xor     ecx, ecx

vec_loop:
    # Load 4 doubles from x at offset rcx*32
    vmovupd ymm1, [rsi + rcx*8*4]
    # Load 4 doubles from y at offset rcx*32 and multiply
    vmulpd  ymm1, ymm1, [rdx + rcx*8*4]
    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm1

    inc     ecx
    cmp     ecx, eax
    jl      vec_loop

    # Reduce the 4 lanes of ymm0 to a single sum
    # ymm0 has lanes: [s0, s1, s2, s3]
    # Get upper 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = [s2, s3]
    # Get lower 128 bits
    vextractf128 xmm2, ymm0, 0   # xmm2 = [s0, s1]

    # Add the two halves: [s0+s2, s1+s3]
    vaddpd  xmm1, xmm1, xmm2    # xmm1 = [s0+s2, s1+s3]

    # Now add the two elements in xmm1
    # xmm1 = [a, b] where a = s0+s2, b = s1+s3
    # We want a + b
    # Move high to low, or use shuffle
    # Shuffle to get [a, a]
    movhlps xmm2, xmm1          # xmm2 = [b, b]
    vaddsd  xmm0, xmm1, xmm2    # xmm0 = [a+b, ...]

    # Scalar loop: process remaining elements from rax to n
    # rcx = rax (which is n & -4), while rcx < n
    mov     rcx, rax

    # Check if there are remaining elements
    cmp     rcx, rdi
    jge     done

scalar_loop:
    # Load x[i]
    vmovsd  xmm1, [rsi + rcx*8]
    # Load y[i] and multiply
    vmulpd  xmm1, xmm1, [rdx + rcx*8]
    # Add to accumulator (only need the low double)
    vaddsd  xmm0, xmm0, xmm1

    inc     rcx
    cmp     rcx, rdi
    jl      scalar_loop

done:
    vzeroupper
    ret

    .size dot, .-dot
