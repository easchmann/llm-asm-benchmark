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
    # i = 0
    xor     rcx, rcx

    # Precompute pointers: x + 0, y + 0
    # We'll use rsi and rdx as base pointers and increment them
    # Actually, let's use indexed addressing with rcx as index

    # Since rax is the number of vector iterations (n/4), we can loop while rcx < rax
    # Each iteration processes 4 elements at offset rcx*4 * 8 = rcx*32 bytes

    # Load and multiply 4 doubles from x and y
    # x + rcx*32, y + rcx*32
    vec_loop:
    # Load 4 doubles from x at offset rcx*32
    vmovupd ymm1, [rsi + rcx*32]
    # Load 4 doubles from y at offset rcx*32
    vmulpd  ymm1, ymm1, [rdx + rcx*32]
    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm1

    inc     rcx
    cmp     rcx, rax
    jne     vec_loop

    # Reduce the 4 lanes of ymm0 to a single sum
    # ymm0 has lanes: [s0, s1, s2, s3]
    # Add upper 128 bits to lower 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits = [s2, s3]
    # Move lower 128 bits
    vmovdqa  xmm2, ymm0          # This won't work directly, let's use another approach

    # Better: use vextractf128 to get both halves
    # Actually, let me reconsider
    # ymm0: [s0 | s1 | s2 | s3]
    # We want to compute s0+s1+s2+s3

    # Get upper half
    vextractf128 xmm1, ymm0, 1   # xmm1 = [s2, s3]
    # Get lower half
    # Move the lower 128 bits of ymm0 to a separate register
    # We can use vextractf128 with imm8=0
    vextractf128 xmm2, ymm0, 0   # xmm2 = [s0, s1]

    # Add the two halves: [s0+s2, s1+s3]
    vaddpd  xmm1, xmm1, xmm2    # xmm1 = [s0+s2, s1+s3]

    # Now add the two elements in xmm1
    # xmm1 = [a, b] where a = s0+s2, b = s1+s3
    # We want a + b
    # Move high to low, or use shuffle
    # Shuffle to get [a, a]
    movhlps xmm2, xmm1          # xmm2 = [b, b]
    vaddsd  xmm1, xmm1, xmm2    # xmm1 = [a+b, ...]

    # Move result to xmm0
    vmovsd  xmm0, xmm1

    # Scalar loop: process remaining elements from rax to n
    # i = rax (which is n & -4), while i < rdi (n)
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
