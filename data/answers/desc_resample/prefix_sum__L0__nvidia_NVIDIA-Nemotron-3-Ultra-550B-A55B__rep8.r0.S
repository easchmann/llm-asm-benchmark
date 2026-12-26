.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = out (output array)
    # n >= 1 guaranteed

    # Quick check for small n (<= 3) to skip vector setup overhead
    cmp $3, %rdi
    jbe .Lscalar

    # Vectorized loop: process 4 elements (256-bit) per iteration
    xor %rax, %rax          # index = 0
    xor %r8, %r8            # running sum s = 0
    mov %rdi, %rcx          # copy n
    shr $2, %rcx            # rcx = n / 4 (number of vector iterations)
    test %rcx, %rcx
    jz .Lscalar_remainder   # Should not happen if n>=4, but safe

.Lvector_loop:
    # Broadcast current running sum (s in r8) to all lanes of YMM2
    vpbroadcastq %r8, %ymm2

    # Load 4 elements from input (unaligned)
    vmovdqu (%rsi, %rax, 8), %ymm0

    # --- Inclusive Scan of 4 elements in YMM0 ---
    # YMM0 layout: [a0, a1 | a2, a3] (two 128-bit lanes)

    # Step 1: Add adjacent pairs within each 128-bit lane (stride 1)
    # YMM1 = YMM0 shifted right by 8 bytes (1 qword) per lane
    vpsrldq $8, %ymm0, %ymm1
    # YMM0 = YMM0 + YMM1 -> [a0, a0+a1 | a2, a2+a3]
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 2: Propagate sum of first lane (a0+a1) to second lane
    # Extract low 128 bits (lane 0) -> XMM1 = [a0, a0+a1]
    vextracti128 $0, %ymm0, %xmm1
    # Broadcast the second qword (a0+a1) of XMM1 to both slots
    # Imm 0x55 = 01010101b selects index 1 for both results
    vpermq $0x55, %xmm1, %xmm1        # XMM1 = [a0+a1, a0+a1]
    # Insert broadcasted sum into high lane of YMM1 (low lane from YMM0)
    vinserti128 $1, %xmm1, %ymm0, %ymm1  # YMM1 = [a0, a0+a1, a0+a1, a0+a1]
    # Add to get full scan: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpaddq %ymm1, %ymm0, %ymm0

    # Add running sum 's' (broadcasted in YMM2)
    vpaddq %ymm2, %ymm0, %ymm0

    # Store result to output (unaligned)
    vmovdqu %ymm0, (%rdx, %rax, 8)

    # Update running sum 's' (R8) with last element of scanned vector (total sum of this chunk)
    # Extract high 128 bits (lane 1) -> XMM1 = [sum2, sum4]
    vextracti128 $1, %ymm0, %xmm1
    # Broadcast last element (sum4)
    vpermq $0x55, %xmm1, %xmm1        # XMM1 = [sum4, sum4]
    # Move low 64 bits to R8
    vmovq %xmm1, %r8

    # Next chunk
    add $4, %rax
    dec %rcx
    jnz .Lvector_loop

.Lscalar_remainder:
    # Handle remaining 0-3 elements (n % 4)
    # Remainder = original_n & 3. RDI still holds original n.
    mov %rdi, %rcx
    and $3, %rcx
    jz .Lend

.Lscalar_loop:
    mov (%rsi, %rax, 8), %r9
    add %r9, %r8
    mov %r8, (%rdx, %rax, 8)
    inc %rax
    dec %rcx
    jnz .Lscalar_loop

.Lend:
    vzeroupper
    ret

# Scalar fallback for n <= 3
.Lscalar:
    xor %rax, %rax      # index
    xor %r8, %r8        # sum
    mov %rdi, %rcx      # count
    test %rcx, %rcx
    jz .Lend
.Lscalar_loop2:
    mov (%rsi, %rax, 8), %r9
    add %r9, %r8
    mov %r8, (%rdx, %rax, 8)
    inc %rax
    dec %rcx
    jnz .Lscalar_loop2
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
