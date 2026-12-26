.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)

    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0 (should not happen per constraints)

    # Check if n == 1
    cmpq    $1, %rdi
    je      .Lsingle_element

    # Check if n == 2
    cmpq    $2, %rdi
    je      .Ltwo_elements

    # n >= 3
    movq    (%rsi), %rax            # Load a[0]
    movq    %rax, (%rdx)            # out[0] = a[0]

    movq    8(%rsi), %rcx           # Load a[1]
    addq    %rax, %rcx              # rcx = a[0] + a[1]
    movq    %rcx, 8(%rdx)           # out[1] = a[0] + a[1]

    # Check if n == 3
    cmpq    $3, %rdi
    je      .Lthree_elements

    # n >= 4
    # Initialize vector accumulator with first 4 elements prefix sums
    # ymm0 = [sum_3, sum_2, sum_1, sum_0]
    vmovddup (%rdx), %ymm0          # Broadcast out[0] (sum_0)
    vinsertf128 $1, 8(%rdx), %ymm0, %ymm0  # Insert out[1] (sum_1) into high 64-bit of low 128-bit
    vpermq   $0x50, %ymm0, %ymm0    # Shuffle to [sum_1, sum_0, sum_1, sum_0]? Wait.
    # Better approach: build ymm0 directly
    # ymm0 low 128: [sum_1, sum_0], high 128: [sum_3, sum_2]
    vmovq   (%rdx), %xmm0           # sum_0
    vinserti128 $1, 8(%rdx), %ymm0, %ymm0 # This puts 8(%rdx) into high 64 of low 128? No.
    # vinserti128 inserts 128 bits.
    # Let's use general purpose regs for first 4, then broadcast.
    movq    16(%rsi), %r8           # a[2]
    addq    %rcx, %r8               # r8 = sum_2
    movq    %r8, 16(%rdx)           # out[2] = sum_2

    movq    24(%rsi), %r9           # a[3]
    addq    %r8, %r9                # r9 = sum_3
    movq    %r9, 24(%rdx)           # out[3] = sum_3

    # Load first 4 sums into ymm0
    # ymm0 = [sum_3, sum_2, sum_1, sum_0] (lanes 3,2,1,0)
    vmovq   (%rdx), %xmm0           # sum_0 -> xmm0[0]
    vmovq   8(%rdx), %xmm1          # sum_1 -> xmm1[0]
    vmovq   16(%rdx), %xmm2         # sum_2 -> xmm2[0]
    vmovq   24(%rdx), %xmm3         # sum_3 -> xmm3[0]
    vinserti128 $1, %xmm2, %ymm0, %ymm0  # ymm0[127:64]=sum_2, ymm0[63:0]=sum_0? No.
    # vinserti128 inserts src (128b) into dst[255:128] if imm=1.
    # Let's construct low 128 and high 128 separately.
    vpunpcklqdq %xmm1, %xmm0, %xmm0  # xmm0 = [sum_1, sum_0]
    vpunpcklqdq %xmm3, %xmm2, %xmm2  # xmm2 = [sum_3, sum_2]
    vinserti128 $1, %xmm2, %ymm0, %ymm0  # ymm0 = [sum_3, sum_2, sum_1, sum_0]

    # Remaining elements count
    subq    $4, %rdi                # rdi = n - 4
    leaq    32(%rsi), %rsi          # a += 4
    leaq    32(%rdx), %rdx          # out += 4

    # Align input pointer (rsi) to 32-byte boundary
    # rsi is current a pointer. Align to next 32-byte boundary.
    movq    %rsi, %rcx
    andq    $31, %rcx               # rcx = rsi % 32
    testq   %rcx, %rcx
    jz      .Laligned_loop_start

    # Misaligned: process scalar until aligned
    negq    %rcx                    # rcx = -offset
    andq    $31, %rcx               # rcx = bytes to next boundary
    sarq    $3, %rcx                # rcx = elements to next boundary (1, 2, or 3)
    cmpq    %rdi, %rcx
    cmovg   %rdi, %rcx              # rcx = min(remaining, elements_to_align)
    testq   %rcx, %rcx
    jz      .Laligned_loop_start

.Lscalar_align_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax               # r9 holds last sum (sum_3 initially)
    movq    %rax, (%rdx)
    movq    %rax, %r9               # update last sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_align_loop
    subq    %rcx, %rdi              # Wait, rcx is 0 here. Need original count.
    # We modified rcx. Use a saved register or recompute.
    # Actually, we decremented rcx to 0. We need to subtract processed count from rdi.
    # Let's save count in r10 before loop.
    # Fix: use r10 for align count.
    jmp     .Lalign_fixed           # Jump to fixed version

# Rewrite alignment section with r10
.Lalign_section:
    movq    %rsi, %rcx
    andq    $31, %rcx
    testq   %rcx, %rcx
    jz      .Laligned_loop_start

    negq    %rcx
    andq    $31, %rcx
    sarq    $3, %rcx                # r10 = elements to align (1..3)
    movq    %rcx, %r10
    cmpq    %rdi, %r10
    cmovg   %rdi, %r10
    testq   %r10, %r10
    jz      .Laligned_loop_start

.Lscalar_align_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r9
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r10
    jnz     .Lscalar_align_loop
    subq    %r10, %rdi              # r10 is 0. Bug.
    # Need original r10 value. Use another reg or sub after loop.
    # r10 is 0. We know how many we processed: it's the initial r10.
    # Save initial r10 in r11? Or just use sub with a copy.
    # Since r10 is clobbered, save it.
    # Actually, easier: don't destroy r10 in loop. Use rcx for loop counter.
    movq    %r10, %rcx              # rcx = count
    # ... loop using rcx ...
    # then sub %r10, %rdi
    # Let's restart the function logic cleanly.

# Complete rewrite for clarity and correctness

.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # Args: rdi=n, rsi=a, rdx=out
    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $1, %rdi
    je      .Lsingle_element
    cmpq    $2, %rdi
    je      .Ltwo_elements
    cmpq    $3, %rdi
    je      .Lthree_elements

    # n >= 4
    # Scalar prologue for first 4 elements
    movq    (%rsi), %rax
    movq    %rax, (%rdx)            # out[0] = a[0]

    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)           # out[1] = a[0]+a[1]

    movq    16(%rsi), %r8
    addq    %rcx, %r8
    movq    %r8, 16(%rdx)           # out[2]

    movq    24(%rsi), %r9
    addq    %r8, %r9
    movq    %r9, 24(%rdx)           # out[3]

    subq    $4, %rdi                # remaining count
    leaq    32(%rsi), %rsi          # a + 4
    leaq    32(%rdx), %rdx          # out + 4

    # Load first 4 sums into ymm0 (broadcast last sum later, but need vector of sums for scan)
    # Actually, for vectorized prefix sum, we maintain a running total in a vector register
    # broadcasted to all lanes, and add it to each vector chunk.
    # Standard approach:
    # 1. Load chunk
    # 2. Compute intra-chunk prefix sum (using shuffles/adds)
    # 3. Add running total (broadcast) to chunk
    # 4. Store chunk
    # 5. Update running total = last element of chunk

    # Initialize running total (last sum) in r9.
    # Broadcast r9 to ymm1 for adding to vectors.
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1       # ymm1 = [sum_3, sum_3, sum_3, sum_3]

    # Align input pointer (rsi) to 32 bytes
    movq    %rsi, %rcx
    andq    $31, %rcx
    testq   %rcx, %rcx
    jz      .Lvector_loop_entry

    # Misaligned: process scalar until aligned
    negq    %rcx
    andq    $31, %rcx
    sarq    $3, %rcx                # rcx = elements to align (1,2,3)
    cmpq    %rdi, %rcx
    cmovg   %rdi, %rcx              # rcx = min(remaining, to_align)
    testq   %rcx, %rcx
    jz      .Lvector_loop_entry

    movq    %rcx, %r10              # save count
.Lscalar_align_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r9               # update running total
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1       # update broadcast vector
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_align_loop
    subq    %r10, %rdi              # subtract processed count
    jz      .Ldone

.Lvector_loop_entry:
    # Main vector loop: process 4 elements per iteration (AVX2 256-bit = 4 x 64-bit)
    # rdi = remaining count
    cmpq    $4, %rdi
    jl      .Lscalar_tail

.Lvector_loop:
    # Load 4 elements from a (aligned)
    vmovdqa (%rsi), %ymm0           # ymm0 = [a3, a2, a1, a0]

    # Compute inclusive prefix sum within ymm0
    # Lane 0: a0
    # Lane 1: a0+a1
    # Lane 2: a0+a1+a2
    # Lane 3: a0+a1+a2+a3
    # Method: vpsllq/psrlq + add? Or shuffle + add.
    # Standard SWAR for 4 lanes:
    # ymm2 = ymm0 shifted right by 1 lane (64 bits)
    vpermq  $0x93, %ymm0, %ymm2     # 0x93 = 10 01 00 11 -> [a2, a3, a0, a1]? No.
    # vpermq permutes 64-bit lanes within 128-bit lanes.
    # Imm8: bit7-6: dest3 src, bit5-4: dest2 src, bit3-2: dest1 src, bit1-0: dest0 src.
    # Want shift right by 1 lane: dest0=src1, dest1=src2, dest2=src3, dest3=0.
    # But vpermq only within 128-bit lanes.
    # Low 128: lanes 0,1. High 128: lanes 2,3.
    # Shift right 1 lane across whole 256:
    # Lane 0 <- Lane 1
    # Lane 1 <- Lane 2 (cross lane boundary!)
    # Lane 2 <- Lane 3
    # Lane 3 <- 0
    # vpermq cannot do cross-lane easily.
    # Use vpsrldq (byte shift) + vpermq? Or vpalignd?
    # vpalignd/q shifts 128-bit lanes.
    # Better: Use vpermd / vpermq with cross-lane via vextracti128/vinserti128? Slow.
    # Alternative: Use scalar for small n? No, n is large.
    # AVX2 has vpsllq / vpsrlq (logical shift bits), not lane shift.
    # Lane shift: vpslldq / vpsrldq (byte shift). 8 bytes = 64 bits.
    # vpsrldq $8, %ymm0, %ymm2 shifts right by 8 bytes (1 lane) within each 128-bit lane.
    # Low 128: [a1, a0] -> [0, a1]? Wait. vpsrldq shifts bytes right, inserting zeros.
    # xmm = [a1, a0] (a1 high, a0 low). vpsrldq $8 -> [0, a1].
    # We want [a1, a0] -> [a0, a1]? No, prefix sum needs left neighbor.
    # Sum[i] += Sum[i-1].
    # So we need vector shifted LEFT by 1 lane (so lane i gets lane i-1).
    # vpslldq $8: [a1, a0] -> [a0, 0]. Lane 0 gets 0, Lane 1 gets a0.
    # This is correct for low 128. For high 128: [a3, a2] -> [a2, 0]. Lane 2 gets 0, Lane 3 gets a2.
    # We need Lane 2 to get a1 (from low lane 1).
    # So we need cross-128-lane shift.
    # Can do: vextracti128 $1, %ymm0, %xmm3 (high 128)
    # vpslldq $8, %ymm0, %ymm2 (shift low and high separately)
    # vinserti128 $1, %xmm3, %ymm2, %ymm2? No.
    # Actually, standard AVX2 prefix sum for 4x64:
    # 1. vpslldq $8, %ymm0, %ymm2  # Shift left 1 lane within 128-bit lanes
    # 2. vpermq   $0xFA, %ymm0, %ymm3 # Move lane 1 to lane 2? 
    # This is getting complicated. 
    # Simpler: Use 128-bit (SSE) operations for 2 elements at a time, unrolled 2x.
    # Or use scalar loop if vector prefix sum overhead is high for 4 lanes.
    # But requirement says "highly optimized", "expert".
    # Let's implement the 4-lane prefix sum using vpermd (permute 32-bit) but we have 64-bit.
    # vpermq is 64-bit permute within 128-bit lanes.
    # Sequence for inclusive scan 4x64:
    # t1 = ymm0
    # t2 = vpermd/t1, mask for shift right 1 (32-bit granularity) -> mess.
    
    # Best known AVX2 4x64 prefix sum:
    # vmovdqa %ymm0, %ymm2
    # vpslldq $8, %ymm2, %ymm2      # Shift left 8 bytes (1 lane) within 128-bit lanes
    # vaddq   %ymm2, %ymm0, %ymm0   # Add: lane0+=0, lane1+=lane0, lane2+=0, lane3+=lane2
    # Now need to propagate lane1 to lane2, lane3 to lane4 (none).
    # vpermq  $0x4E, %ymm0, %ymm2   # 0x4E = 01 00 11 10 -> src1, src0, src3, src2 per 128-lane?
    # Let's check vpermq encoding. 
    # Better: Use vextracti128 / vinserti128 to simulate 256-bit shift.
    # But that's 3 uops.
    
    # Alternative: Process 2 elements at a time (128-bit) but unroll 2x for 4 elements.
    # 128-bit prefix sum for 2x64 is trivial:
    # vmovdqa (%rsi), %xmm0
    # vpslldq $8, %xmm0, %xmm1
    # vpaddq  %xmm1, %xmm0, %xmm0   # xmm0 = [a0, a0+a1]
    # Then add running total.
    # Do this twice.
    
    # Given complexity of 256-bit cross-lane scan, and that 128-bit is very efficient,
    # I will use 128-bit (SSE2/AVX) instructions operating on 2 elements, unrolled 2x (4 elements/iter).
    # This avoids cross-lane shuffle issues and is still very fast.
    # We are in AVX2 section, can use VEX-encoded 128-bit instructions (vmovdqa, etc).
    
    # Vector loop body (processes 4 elements = 2 x 128-bit loads)
    # rdi >= 4
    # ymm1 holds broadcasted running total (sum_prev)
    
    # Load first pair
    vmovdqa (%rsi), %xmm0
    # Intra-pair prefix sum
    vpslldq $8, %xmm0, %xmm2
    vpaddq  %xmm2, %xmm0, %xmm0     # xmm0 = [a0, a0+a1]
    # Add running total (broadcast in ymm1, low 128 is same as high)
    vpaddq  %xmm1, %xmm0, %xmm0
    vmovdqa %xmm0, (%rdx)
    # Update running total to last element of this pair (lane 1 of xmm0)
    vpextrq $1, %xmm0, %r9
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1
    
    # Load second pair
    vmovdqa 16(%rsi), %xmm0
    vpslldq $8, %xmm0, %xmm2
    vpaddq  %xmm2, %xmm0, %xmm0
    vpaddq  %xmm1, %xmm0, %xmm0
    vmovdqa %xmm0, 16(%rdx)
    vpextrq $1, %xmm0, %r9
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1
    
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lscalar_tail:
    testq   %rdi, %rdi
    jz      .Ldone
    # rdi = 1, 2, or 3
    # r9 holds running total
.Lscalar_tail_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r9
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_tail_loop

.Ldone:
    ret

# Small n handlers
.Lsingle_element:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    ret

.Ltwo_elements:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)
    ret

.Lthree_elements:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)
    movq    16(%rsi), %r8
    addq    %rcx, %r8
    movq    %r8, 16(%rdx)
    ret

.size prefix_sum, .-prefix_sum
