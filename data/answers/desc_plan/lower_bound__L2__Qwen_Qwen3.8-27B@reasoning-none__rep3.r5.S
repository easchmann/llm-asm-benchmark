    .text
    .globl lower_bound
    .p2align 4

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    # Reserve space for constant vectors
    # We need:
    # - 32 bytes for vector of 1s (for mid+1)
    # We don't strictly need to store n on stack if we use vpbroadcastq from a register?
    # vpbroadcastq ymm, m64 requires memory operand.
    # So we store n in a 64-bit memory slot.
    subq    $32, %rsp

    # Save arguments
    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rcx, %r14        # r14 = keys
    movq    %r8,  %r15        # r15 = idx

    testq   %rbx, %rbx
    je      .Ldone

    # Set up constant vectors on stack
    # Vector of 1s at -32(%rsp)
    movq    $1, -32(%rsp)
    movq    $1, -24(%rsp)
    movq    $1, -16(%rsp)
    movq    $1, -8(%rsp)
    
    # Store n at -24(%rsp)? No, -32 is used.
    # Let's use -32(%rsp) for 1s.
    # Where do we put n?
    # We can just use the stack for 1s.
    # For n, we can use vpbroadcastq from a memory location.
    # Let's store n at -32(%rsp) + 16? No, keep it simple.
    # We'll store n at -32(%rsp) and shift 1s?
    # Better: allocate more space.
    # Actually, I already allocated 32 bytes.
    # I will store the vector of 1s in YMM7 at start of loop or keep it on stack.
    # Let's store 1s at -32(%rsp).
    # We need a place for 'n' to broadcast.
    # Let's store n at -32(%rsp) and just reload 1s? No.
    # Let's change stack layout:
    # -32: 1,1,1,1
    # -16: (unused/align)
    # -8 : (unused)
    # We need 64 bits for n.
    # Let's just use the register %r11 for n and load it into a YMM via broadcast?
    # vpbroadcastq ymm, m64. 
    # I can store n on the stack temporarily.
    # Let's store n at -32(%rsp) and put 1s in a register once?
    # Or just compute 1s every time? vmovdqu is cheap.
    # Let's store n at -32(%rsp) and use -24(%rsp) for 1s?
    # No, let's just allocate 64 bytes.
    # I'll adjust the subq.
    
    # Reset stack alignment logic in head:
    # Current: subq $32, %rsp
    # Stack: 
    # [rsp+0..7]: 1
    # [rsp+8..15]: 1
    # [rsp+16..23]: 1
    # [rsp+24..31]: 1
    # I need 8 bytes for n.
    # Let's just use %r11 to store n on stack at -32(%rsp) and assume 1s are in a register?
    # No, I'll just store n at -32(%rsp) and load 1s from stack into YMM7 once?
    # Or better, store 1s at -32(%rsp) and store n at ... somewhere else?
    # Let's just store n in a variable on stack and load it.
    
    # Actually, I can use `vpbroadcastq %ymm1, (%r11)`? No, r11 is a register, not a memory address.
    # `vpbroadcastq %ymm1, (%r11)` would broadcast from the memory address contained in r11.
    # I need to store n in memory.
    
    # Let's use -32(%rsp) for the vector of 1s.
    # And store n at -32(%rsp) ... wait.
    # Let's just store n at -32(%rsp) and load 1s from immediate? No.
    # Let's store 1s at -32(%rsp) and n at ... 
    # I'll allocate 40 bytes.
    
    # Okay, restarting stack setup to be safe.
    # Pop previous pushes are not done yet.
    # I am still in the function prologue.
    # I will re-do the subq.
    
    # I already did subq $32. 
    # I will add another 32.
    subq    $32, %rsp          # Total 64 bytes reserved
    
    # Layout:
    # -64..-33: Vector of 1s
    # -32..-25: n (stored here)
    
    movq    $1, -64(%rsp)
    movq    $1, -56(%rsp)
    movq    $1, -48(%rsp)
    movq    $1, -40(%rsp)
    
    movq    %r11, -32(%rsp)    # Store n for broadcast

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Load 4 keys
    vmovdqu %ymm3, (%r14)
    addq    $32, %r14

    # Initialize low = 0
    vxorps  %ymm0, %ymm0, %ymm0

    # Initialize high = n
    vpbroadcastq %ymm1, -32(%rsp)

    # Load vector of 1s into ymm7
    vmovdqu %ymm7, -64(%rsp)

.Lvec_inner:
    # Check termination: low == high for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vpcmpeqq %ymm5, %ymm5, %ymm5         # ymm5 = (diff == 0) ? -1 : 0
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1          # sum = low + high
    vpsrlq  %ymm2, $1                    # mid = sum >> 1

    # Gather sorted[mid]
    # Syntax: vgatherdq ymm, [base + ymm*8]
    # AT&T: vgatherdq %ymm4, (%r12, %ymm2, 8)
    # Note: Some assemblers require the scale to be explicit.
    # Intel: VGATHERDQ xmm/ymm, [base + index*8]
    # GAS: vgatherdq %ymm4, (%r12, %ymm2, 8)
    vgatherdq %ymm4, (%r12, %ymm2, 8)

    # Compare: sorted[mid] < key ?
    # vpcmpltdq ymm_dst, ymm_src1, ymm_src2 -> dst = src1 < src2
    # We want: sorted[mid] < keys[t]
    vpcmpltdq %ymm5, %ymm4, %ymm3        # ymm5 = (sorted < key) ? -1 : 0

    # mid + 1
    # ymm7 is 1s.
    # We need a temp for mid+1 to not clobber ymm2 (mid) before we use it for high update.
    # ymm6 = mid + 1
    vpmovsxdq? No. Just vpaddq.
    # But ymm7 is 1s.
    # vpxor %ymm6, %ymm6, %ymm6 ? No.
    # Let's use ymm6.
    vxorps  %ymm6, %ymm6, %ymm6          # ymm6 = 0 (to prepare)
    # Actually, just:
    vmovdqu %ymm6, (%r12, %ymm2, 8)? No.
    # We already have ymm4.
    # We want ymm6 = ymm2 + 1.
    # But ymm2 is mid.
    # We can do: vpaddq %ymm6, %ymm2, %ymm7.
    vpaddq  %ymm6, %ymm2, %ymm7          # ymm6 = mid + 1

    # Update low: if sorted[mid] < key, low = mid + 1; else low unchanged
    # vpblendmdq ymm_dst, ymm_src1, ymm_src2, ymm_mask
    # dst = (mask & src2) | (~mask & src1)
    # We want: mask ? mid+1 (ymm6) : low (ymm0)
    # src1 = low (ymm0), src2 = mid+1 (ymm6), mask = ymm5
    vpblendmdq %ymm0, %ymm0, %ymm6, %ymm5

    # Update high: if sorted[mid] >= key, high = mid; else high unchanged
    # Inverse mask needed.
    # ymm5 is mask (sorted < key).
    # We need ~mask for high.
    # vpxor %ymm5, %ymm5, %ymm5? No.
    # Create all-ones: vpcmpeqq %ymm5, %ymm5, %ymm5 (already 1s where true).
    # Invert: vpxor with -1.
    # Or just use vpxor %ymm5, %ymm5, ymm_all_ones.
    # We can generate all ones: vpcmpeqq %ymm5, %ymm5, %ymm5.
    # Wait, ymm5 is currently the mask from vpcmpltdq. It is 0 or -1.
    # To invert: vpxor %ymm5, %ymm5, %ymm5? No, that makes it 0.
    # vpsubq %ymm5, %ymm5, %ymm_all_ones?
    # Let's use a temp register for all ones.
    # vxorps %ymm6... no, ymm6 is used for mid+1.
    # We can just compute ~ymm5 using:
    # vpcmpneqdq? No.
    # vpsubq %ymm5, %ymm5, %ymm5 -> 0 - mask. If mask is -1, 0 - (-1) = 1. If mask is 0, 0 - 0 = 0.
    # This doesn't give ~mask (all bits set).
    # ~mask needs to be -1 where mask is 0, and 0 where mask is -1.
    # vpxor %ymm5, %ymm5, ymm_all_ones.
    # Let's generate ymm_all_ones in a scratch register, say ymm6? No, ymm6 is mid+1.
    # Use ymm1? No, ymm1 is high.
    # Use ymm4? ymm4 is sorted_vals. We don't need it anymore.
    # vpcmpeqq %ymm4, %ymm4, %ymm4 -> ymm4 = all ones.
    vpcmpeqq %ymm4, %ymm4, %ymm4         # ymm4 = -1 (all ones)
    vpxorq   %ymm5, %ymm5, %ymm4         # ymm5 = ~mask (0 where sorted<key, -1 where sorted>=key)
    
    # Now update high:
    # if ~mask (sorted >= key), high = mid (ymm2); else high unchanged (ymm1)
    # src1 = high (ymm1), src2 = mid (ymm2), mask = ~ymm5 (which is in ymm5 now? No, ymm5 was inverted?
    # Wait.
    # Original ymm5: (sorted < key) ? -1 : 0
    # vpcmpeqq ymm4, ymm4, ymm4 -> -1
    # vpxorq ymm5, ymm5, ymm4 -> ymm5 = ~(sorted < key) = (sorted >= key) ? -1 : 0
    # So ymm5 is now the mask for "update high".
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm5

    jmp     .Lvec_inner

.Lvec_done:
    # Store results
    vmovdqu (%r15), %ymm0
    addq    $32, %r15
    subq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_start:
    testq   %rbx, %rbx
    je      .Ldone

.Lscalar_loop:
    movq    (%r14), %rax        # key
    addq    $8, %r14

    xorq    %r10, %r10          # low = 0
    movq    %r11, %r13          # high = n

.Lscalar_bs:
    cmpq    %r10, %r13
    jge     .Lscalar_store
    addq    %r10, %r13
    sarq    $1, %r13            # mid = (low + high) >> 1
    movq    (%r12, %r13, 8), %rsi  # val = sorted[mid]
    cmpq    %rax, %rsi
    jge     .Lscalar_left
    addq    $1, %r13
    movq    %r13, %r10          # low = mid + 1
    jmp     .Lscalar_bs
.Lscalar_left:
    # high = mid; r13 already holds mid
    jmp     .Lscalar_bs

.Lscalar_store:
    movq    %r10, (%r15)        # store low (which equals high)
    addq    $8, %r15
    subq    $1, %rbx
    testq   %rbx, %rbx
    jne     .Lscalar_loop

.Ldone:
    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
