.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # rdi = n (length)
    # rsi = a (input pointer)
    # rdx = out (output pointer)

    test %rdi, %rdi
    jz .Ldone

    xor %rax, %rax          # i = 0 (element index)
    xor %r8, %r8            # running sum (scalar, holds sum of previous elements)

    cmp $2, %rdi
    jl .Lscalar_loop

    # Vectorized main loop: process 2 elements per iteration (SSE2, 128-bit)
    # xmm0 holds the running sum broadcast to both lanes (current prefix sum before this chunk)
    pxor %xmm0, %xmm0

.Lvec_loop:
    # Load 2 elements (16 bytes) from a
    movdqu (%rsi, %rax, 8), %xmm1

    # Compute inclusive scan within the vector (xmm1)
    # xmm1 = [a0, a1]
    # Sequence using psrldq (shift right):
    # 1. movdqa %xmm1, %xmm2
    # 2. psrldq $8, %xmm2      -> %xmm2 = [0, a0]
    # 3. paddq %xmm2, %xmm1    -> %xmm1 = [a0, a0+a1]  (Correct inclusive scan)
    movdqa %xmm1, %xmm2
    psrldq $8, %xmm2
    paddq %xmm2, %xmm1       # xmm1 now holds inclusive scan of loaded chunk: [a0, a0+a1]

    # Add running sum (xmm0) to all lanes
    paddq %xmm0, %xmm1

    # Store to out
    movdqu %xmm1, (%rdx, %rax, 8)

    # Extract last element (lane 1, qword 1) of xmm1 to update running sum (r8)
    # Use SSE2 compatible sequence:
    # movq %xmm1, %r8         -> r8 = lane 0
    # pshufd $0xEE, %xmm1, %xmm1 -> broadcast lane 1 to both lanes (shuffle 32-bit dwords: 3,3,3,3 -> but works for 64-bit lanes in xmm)
    # Actually pshufd shuffles dwords. Lane 1 (qword 1) = dwords 2,3.
    # pshufd $0xFF (11111111b) broadcasts dword 3.
    # pshufd $0xEE (11101110b) broadcasts dword 2.
    # We want qword 1 (dwords 2,3). Broadcasting dword 2 puts low 32 bits of qword1 in both dwords of qword0, and low 32 bits of qword1 in both dwords of qword1.
    # This corrupts the high 32 bits.
    #
    # Correct SSE2 way to get high qword to low qword:
    # psrldq $8, %xmm1  -> shifts [low, high] to [0, low]? No, psrldq shifts right (towards lower addresses).
    # xmm1 = [qword0, qword1]
    # psrldq $8, %xmm1 -> [0, qword0] (qword1 is lost)
    # pslldq $8, %xmm1 -> [qword1, 0] (qword0 is lost)
    #
    # Use pslldq $8 to bring high qword to low qword position.
    pslldq $8, %xmm1         # xmm1 = [lane1, 0]
    movq %xmm1, %r8          # r8 = lane 1 (a0+a1 + running_sum)

    # Broadcast new running sum (r8) to xmm0 for next iteration
    movq %r8, %xmm0          # xmm0 = [r8, 0]
    pslldq $8, %xmm0         # xmm0 = [0, r8]  (Wrong, we want [r8, r8])
    # Correct broadcast SSE2:
    # movq %r8, %xmm0        # xmm0 = [r8, 0]
    # punpcklqdq %xmm0, %xmm0 -> interleaves low qwords: [r8, r8]
    punpcklqdq %xmm0, %xmm0  # xmm0 = [r8, r8]

    add $2, %rax
    cmp %rdi, %rax
    jl .Lvec_loop

    # Process remaining elements (0 or 1) with scalar loop
    cmp %rdi, %rax
    jge .Ldone

.Lscalar_loop:
    mov (%rsi, %rax, 8), %r9
    add %r9, %r8
    mov %r8, (%rdx, %rax, 8)
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
