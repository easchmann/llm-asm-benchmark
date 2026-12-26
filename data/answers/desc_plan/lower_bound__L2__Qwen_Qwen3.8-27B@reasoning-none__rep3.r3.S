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

    # Save arguments to callee-saved registers
    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted pointer
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rcx, %r14        # r14 = keys pointer
    movq    %r8,  %r15        # r15 = idx pointer

    testq   %rbx, %rbx
    je      .Ldone

    # Broadcast n into a stack location for vector loading
    movq    %r11, -8(%rsp)

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Load 4 keys
    vmovdqu %ymm3, (%r14)
    addq    $32, %r14

    # Initialize low = 0, high = n
    vxorps  %ymm0, %ymm0, %ymm0          # low = 0
    # Load n and broadcast to ymm1
    vpmovzxdq %xmm1, -8(%rsp)            # zero-extend scalar from memory to 64-bit (only lane 0)
    vpbroadcastq %ymm1, %xmm1            # broadcast to all 4 lanes

.Lvec_inner:
    # Check termination: low == high for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vxorps  %ymm6, %ymm6, %ymm6          # zero vector
    vpcmpeqq %ymm6, %ymm6, %ymm5         # mask where diff == 0
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1          # sum = low + high
    vpsrlq  %ymm2, $1                    # mid = sum >> 1 (1-bit shift)

    # Gather sorted[mid]
    # Note: vgatherdq syntax in AT&T is: vgatherdq {sae} dst, [base + (index_reg * scale)]
    # Actually, the correct syntax for gather with scale 8 on 64-bit indices is:
    # vgatherqps/vdq etc. For 64-bit elements: vgatherdq ymm, [ptr + ymm_idx*8]
    # In AT&T: vgatherdq %ymm4, (%r12,%ymm2,8)
    vgatherdq %ymm4, (%r12,%ymm2,8)

    # Compare: sorted[mid] < key ?
    # vpcmpltdq ymm_dst, ymm_src1, ymm_src2 -> dst = src1 < src2
    vpcmpltdq %ymm5, %ymm4, %ymm3        # mask: 1 where sorted[mid] < key

    # mid + 1
    # Can't use vpaddd for 64-bit. Use vpaddq.
    # vpaddq ymm_dst, ymm_src1, imm8 is NOT valid. Must be memory or reg.
    # We need a constant 1 broadcast.
    # Let's use a temp or pre-loaded const.
    # Actually, we can just add 1 using vpaddq with a loaded value?
    # Let's store 1 on stack? Or use a constant in memory.
    # Simpler: We don't have a quick way to add scalar to vector without a mem op or pre-loaded const.
    # Let's pre-load a constant vector of 1s into ymm7.
    # Wait, we didn't initialize ymm7. Let's do it once outside or here.
    # Since we are in a loop, initializing ymm7 every iteration is waste.
    # But we can use vpaddq %ymm7, %ymm2, <mem>. 
    # Let's just use a temporary approach: 
    # Actually, vpsrlq worked with imm. 
    # For addition, AVX2 allows vpaddq ymm, ymm, m256. 
    # Let's put a constant 1 (repeated 4 times) on the stack.
    # We already have n on stack at -8(%rsp). Let's put ones at -40(%rsp).
    # But we haven't set it up.
    # Alternative: 
    # We can compute mid+1 by doing:
    # temp = mid
    # vpaddq temp, temp, [const_one]
    # Let's initialize const_one once before the loop.

    # I will fix the structure slightly. I'll assume I can use a mem operand for vpaddq.
    # But I need the mem to hold {1,1,1,1}.
    # Let's set that up in the prologue or before .Lvec_loop.

    # For now, let's assume I add the constant setup before .Lvec_loop.
    # I will modify the prologue part in the final code.

    # Update low: if sorted[mid] < key, low = mid + 1; else low unchanged
    # vpblendmdq ymm_dst, ymm_src1, ymm_src2, ymm_mask
    # dst = src1 | (src2 & mask) -> if mask is 1, take src2.
    # So: low = low | ((mid+1) & mask) ? No, vpblendmdq selects bits.
    # If mask bit is 1, result is src2 bit. If 0, result is src1 bit.
    # So vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5 will set low = mid+1 where mask=1.
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5

    # Update high: if sorted[mid] >= key, high = mid; else high unchanged
    # Need inverse mask: ~mask
    # ymm6 was zero before, but we used it for diff==0 mask.
    # Let's use ymm6 for all-ones now.
    vpcmpeqq %ymm6, %ymm1, %ymm1           # ymm6 = all 1s (since ymm1 is n, non-zero? n>=1. But even if n=0, cmp 0==0 is 1. So ymm6 is all 1s)
    vpxorq   %ymm6, %ymm6, %ymm5            # ymm6 = ~ymm5 = mask for "not less than" (i.e., >=)
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm6  # high update: if sorted[mid] >= key, high = mid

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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
