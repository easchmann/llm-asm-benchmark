    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Prologue: Handle n < 4 using simple scalar code.
    cmpq    $4, %rdi
    jl      .Lscalar_proc

    # --- Scalar Prologue (Indices 0..3) ---
    movq    (%rsi), %rax            # cum = a[0]
    movq    %rax, (%rdx)            # out[0] = cum
    movq    8(%rsi), %rcx           # t = a[1]
    addq    %rax, %rcx              # t += cum
    movq    %rcx, 8(%rdx)           # out[1] = t
    movq    16(%rsi), %rax          # u = a[2]
    addq    %rcx, %rax              # u += t
    movq    %rax, 16(%rdx)          # out[2] = u
    movq    24(%rsi), %rcx          # v = a[3]
    addq    %rax, %rcx              # v += u
    movq    %rcx, 24(%rdx)          # out[3] = v

    # rcx now holds the sum of a[0..3], which is our carry.
    subq    $4, %rdi                # remaining count
    jle     .Ldone                  # if n == 4, we are done.

    addq    $32, %rsi               # a += 4
    addq    $32, %rdx               # out += 4

    vmovq   %rcx, %xmm7             # Move carry to XMM
    vpbroadcastq %xmm7, %ymm7       # YMM7 = [carry, carry, carry, carry]

    # Check if we have enough for vectorized loop (need at least 4 more)
    cmpq    $4, %rdi
    jb      .Lscalar_tail

.Lloop:
    # Load 4 elements
    vmovdqu (%rsi), %ymm1           # ymm1 = [a, b, c, d]
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero

    # Step 1: Shift right by 1 qword within each 128-bit lane.
    # xmm2 = [0, a, 0, c]
    # AT&T order: vpalignr $imm8, src1, src2, dst
    # Conceptually: dst = PShufB-style align of (src2:src1) >> imm
    # Here we want to shift ymm1 right by 8 bytes (insert zero at pos 0).
    # We use vpalignr with source regs swapped to simulate right shift.
    # For XMM lane: [0, a] from aligning xmm3:xmm1 with immediate 8.
    vpalignr $8, %xmm1, %xmm3, %xmm2   # xmm2 = [0, a] in low lane
    # Wait, this is per 128-bit lane in AVX. So for lower lane it becomes [0, a], high lane we need to handle.
    # Actually, vpalignr ymm allows 256-bit operation. Let's do it directly.
    
    # Let's use the standard approach for 4-lane prefix sum:
    
    # Step 1: Shift elements within lanes
    vpermq $0x39, %ymm1, %ymm2    # ymm2 = [0, a, b, c] rotated? No.
    
    # Correct approach using vpsllq (bit shift) is not for element shift. 
    # Let's use vpalignr on ymm1 itself to shift right by 8 bytes.
    # vpalignr $8, ymm1, ymm_zero, ymm_result
    # In AVX2, vpalignr $8, ymm_src1, ymm_src2, ymm_dst
    # For each 128-bit lane: dest = (src2 || src1) >> 8 bytes
    # So vpalignr $8, %ymm1, %ymm3, %ymm2 means low lane: (ymm3_low || ymm1_low) >> 8 = [0, a]
    # high lane: (ymm3_high || ymm1_high) >> 8 = [0, c]
    # Result: ymm2 = [0, a, 0, c]
    
    vpalignr $8, %ymm1, %ymm3, %ymm2    # ymm2 = [0, a, 0, c]
    
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a, a+b, c, c+d]

    # Step 2: Propagate across 128-bit lanes.
    # Need to add (a+b) to elements 2 and 3.
    # Current ymm1 = [a, a+b, c, c+d].
    # Target: ymm1 += [0, 0, a+b, a+b]
    
    # Get (a+b) into all lanes temporarily.
    vpermq   $0x55, %ymm1, %ymm2        # ymm2 = [a+b, a+b, a+b, a+b]
    
    # We want to zero out the low 128-bit lane of ymm2.
    # Table to swap low 64-bit: [0, 0, L0, L1] where L0=a+b, L1=a+b (but from vpermq 0x55 these are index 1).
    # Wait, vpermq 0x55 gives [Lane1, Lane1, Lane1, Lane1] = [a+b, a+b, a+b, a+b]. Correct.
    # Now mask so we only add to elements 2 and 3.
    # We can use vpand with a mask.
    
    # Let's just create mask [0, 0, -1, -1]
    # Or use vpblendd.
    # vpblendd $0xF0, src1, src2, dst... 
    # Actually vpermq 0xFF would give Lane3, vpermq 0xAA gives Lane2.
    # Let's just add Lane1 (a+b) to lanes 2,3 using vpermq $0xEE (lane 2,3 from lane 1,1,0,0? No)
    
    # Let's just do it directly:
    # vpermq $0x44, ymm1, ymm_mask (low lane)
    # Wait, let's simplify. Use vpermq $0x55 to broadcast a+b to all 4 lanes.
    # Then mask the low 128 bits with zero before adding.
    
    # ymm_mask = [0, 0, 1, 1] perfectly for this? No, we need full qword 1s.
    # Let's build mask [-1, -1, 0, 0] to zero out check? Actually just vpand with [0, 0, -1, -1].
    
    # Construct mask [0, 0, -1, -1]
    # vmovdqa.256 .Lmask(%rip), ymm_mask... but memory access during loop is slow.
    # Alternative: vpcmpeqd ymm_mask, ymm_mask, ymm_mask -> all 1s.
    # Then vpand ymm_broadcast, ymm_mask... but that appears all 1s.
    
    # Let's use vpblendd.
    # vpblendd $0xF0, ymm3 (zero), ymm2 (broadcast a+b), ymm2 -> blend elements 2..3 from src2, elements 0..1 from src1(zero)
    # vpblendd imm8, src1, src2, dst
    # 8 32-bit elements. bits 0..3 (0xF) = src1, bits 4..7 (0xF0) = src2.
    # So ymm2 = [zero(32bits)x4, broadcast(32bits)x4 high 128bits]
    # Wait, zeros are 32 bits. This means we zero out the whole low 64-bit and keep full high 64-bit?
    # Let's check. vpermq gives full 64-bit broadcast. vpblendd operates on 32-bit granularity.
    # High 128 bits: 4 x 32-bit dwords = 2 x 64-bit qwords.
    # Low 128 bits: 4 x 32-bit dwords = 2 x 64-bit qwords.
    # We want low 128 bits to be zero, and high 128 bits to be kept.
    # So dwords 0..3 = zero (bits 0..3), dwords 4..7 = src2 (bits 4..7).
    # Imm = 0xF0. Src1 = zero. Src2 = broadcast.
    
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2 # ymm2 = [0, 0, a+b, a+b]
    
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a, a+b, a+b+c, a+b+c+d]

    # Step 3: Add the accumulated carry from previous blocks.
    vpaddq   %ymm7, %ymm1, %ymm1        # ymm1 += carry

    # Store
    vmovdqu  %ymm1, (%rdx)

    # Update Carry for next iteration.
    vpermq   $0xFF, %ymm1, %ymm7        # ymm7 = [L3, L3, L3, L3]

    addq     $32, %rsi
    addq     $32, %rdx
    subq     $4, %rdi
    cmpq     $4, %rdi
    jae      .Lloop

    # --- Scalar Tail ---
.Lscalar_tail:
    testq   %rdi, %rdi
    jle     .Ldone
    # Move carry from YMM to XMM to GPR
    vmovq   %xmm7, %rcx
    
    # loop
.Lscalar_tail_loop:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lscalar_tail_loop
    
.Ldone:
    ret

.Lscalar_proc:
    # Handles 1 <= n < 4.
    movq    (%rsi), %rcx
    movq    %rcx, (%rdx)
    decq    %rdi
    jle     .Ldone
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Lscalar_tail_loop
