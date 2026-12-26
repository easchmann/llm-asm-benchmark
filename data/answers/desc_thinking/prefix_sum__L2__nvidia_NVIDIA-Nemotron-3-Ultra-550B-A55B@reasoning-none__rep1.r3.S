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
    # pslldq $8 shifts left by 8 bytes (64 bits): [a1, 0]
    # paddq adds: [a0+a1, a1] -> wait.
    # We want [a0, a0+a1].
    # Sequence:
    # 1. movdqa %xmm1, %xmm2
    # 2. pslldq $8, %xmm2   -> %xmm2 = [a1, 0]
    # 3. paddq %xmm1, %xmm2 -> %xmm2 = [a0+a1, a1]  (Wrong order)
    #
    # Correct SSE2 Inclusive Scan for 2 elements:
    # movdqa %xmm1, %xmm2
    # psrldq $8, %xmm2      -> %xmm2 = [0, a0]  (Shift right)
    # paddq %xmm2, %xmm1    -> %xmm1 = [a0, a0+a1]  (Correct!)
    #
    # Alternative using pslldq (shift left):
    # movdqa %xmm1, %xmm2
    # pslldq $8, %xmm2      -> %xmm2 = [a1, 0]
    # paddq %xmm2, %xmm1    -> %xmm1 = [a0+a1, a1]
    # Then we need to shuffle to get [a0, a0+a1].
    # psrldq is better.
    movdqa %xmm1, %xmm2
    psrldq $8, %xmm2
    paddq %xmm2, %xmm1      # xmm1 now holds inclusive scan of loaded chunk: [a0, a0+a1]

    # Add running sum (xmm0) to all lanes
    paddq %xmm0, %xmm1

    # Store to out
    movdqu %xmm1, (%rdx, %rax, 8)

    # Extract last element (lane 1, qword 1) of xmm1 to update running sum (r8)
    # pextrq $1, %xmm1, %r8  (Requires SSE4.1)
    # Use SSE2 compatible sequence: movq (gets lane 0), pinsrq (inserts lane 1 to lane 0), movq
    movq %xmm1, %r8         # r8 = lane 0 (a0 + running_sum)
    pinsrq $1, %xmm1, %xmm1 # xmm1 = [lane1, lane1] (copy lane 1 to lane 0)
    movq %xmm1, %r8         # r8 = lane 1 (a0+a1 + running_sum)

    # Broadcast new running sum (r8) to xmm0 for next iteration
    # movq %r8, %xmm0       # xmm0 = [r8, 0]
    # pinsrq $1, %xmm0, %xmm0 # xmm0 = [r8, r8]
    movq %r8, %xmm0
    pinsrq $1, %xmm0, %xmm0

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
