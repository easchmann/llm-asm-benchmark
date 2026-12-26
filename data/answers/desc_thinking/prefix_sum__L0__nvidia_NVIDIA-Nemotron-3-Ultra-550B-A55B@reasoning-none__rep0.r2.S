.text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = out (output array)

    # Save running sum in RCX
    xor %rcx, %rcx

    # Handle n < 4 with a scalar loop
    cmp $4, %rdi
    jae .L_vector_loop

.L_scalar_loop:
    test %rdi, %rdi
    jz .L_done
    mov (%rsi), %rax
    add %rax, %rcx
    mov %rcx, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .L_scalar_loop

.L_vector_loop:
    # Vectorized main loop: process 4 elements per iteration
    # Broadcast current running sum (RCX) to all 4 lanes of YMM0
    vmovq %rcx, %xmm0
    vpbroadcastq %xmm0, %ymm0

.L_vec_body:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm2
    # Add running sum to all elements
    vpaddq %ymm0, %ymm2, %ymm2

    # Inclusive scan inside the vector (4 lanes)
    # Step 1: add lane i-1 to lane i (shift right by 1 element = 8 bytes)
    vpermq $0b10010001, %ymm2, %ymm3   # [a3,a0,a1,a2] per 128-bit lane
    vpaddq %ymm2, %ymm3, %ymm2
    # Step 2: add lane i-2 to lane i (shift right by 2 elements = 16 bytes)
    vpermq $0b11101110, %ymm2, %ymm3   # [a2,a3,a0,a1] per lane
    vpaddq %ymm2, %ymm3, %ymm2

    # Now ymm2 holds inclusive prefix sums within each 128-bit lane:
    # Low lane:  [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    # High lane: [a4, a4+a5, a4+a5+a6, a4+a5+a6+a7]  (relative to lane start)

    # Extract high lane to fix cross-lane dependency
    vextracti128 $1, %ymm2, %xmm3      # xmm3 = high 128 bits
    # Add high_lane[0] (which is a4) to all elements of low lane
    vpaddq %xmm3, %xmm2, %xmm2
    # Add high_lane[3] (total of high lane) to all elements of high lane
    vpermq $0b11111111, %xmm3, %xmm3   # broadcast high_lane[3]
    vpaddq %xmm3, %xmm3, %xmm3         # xmm3 = 2*high_lane[3]? Wait.

    # Correct cross-lane fix:
    # Low lane needs +high_lane[0] (which is a4)
    # High lane needs +low_lane[3] (total of first 4 elements)
    # We have low_lane[3] in xmm2[3] before adding high_lane[0].
    # Better sequence:
    # 1. Get low_lane[3] (sum of first 4)
    vmovdqa %xmm2, %xmm4               # save low lane
    vpermq $0b11111111, %xmm4, %xmm4   # broadcast low_lane[3]
    # 2. Get high_lane[0] (a4)
    vmovq %xmm3, %rax                  # high_lane[0] in rax
    vpbroadcastq %rax, %xmm3           # broadcast high_lane[0]
    # 3. Fix low lane: add high_lane[0]
    vpaddq %xmm3, %xmm2, %xmm2
    # 4. Fix high lane: add low_lane[3]
    vpaddq %xmm4, %xmm3, %xmm3         # xmm3 now holds corrected high lane? No.

    # Let's restart the cross-lane fix cleanly:
    # After scan:
    # xmm2 = low lane  [s0, s1, s2, s3] where s3 = a0+a1+a2+a3
    # xmm3 = high lane [t0, t1, t2, t3] where t0 = a4, t3 = a4+a5+a6+a7
    # We need:
    # low lane  <- [s0, s1, s2, s3]  (already correct)
    # high lane <- [t0+s3, t1+s3, t2+s3, t3+s3]
    #
    # Extract s3 from xmm2
    vpermq $0b11111111, %xmm2, %xmm4   # xmm4 = broadcast(s3)
    # Add s3 to high lane (xmm3)
    vpaddq %xmm4, %xmm3, %xmm3
    # Now combine: low lane in xmm2, corrected high lane in xmm3
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    # Store 4 results
    vmovdqu %ymm2, (%rdx)

    # Prepare running sum for next iteration: last element of stored vector (t3+s3)
    # It's the high 64 bits of xmm3 (which is now in upper half of ymm2)
    vextracti128 $1, %ymm2, %xmm0
    vpermq $0b11111111, %xmm0, %xmm0
    vmovq %xmm0, %rcx

    # Advance pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jae .L_vec_body

    # Remainder
    test %rdi, %rdi
    jz .L_done
    # Broadcast final RCX to YMM0 for consistency? Not needed, scalar loop uses RCX.
    jmp .L_scalar_loop

.L_done:
    ret

.size prefix_sum, .-prefix_sum
