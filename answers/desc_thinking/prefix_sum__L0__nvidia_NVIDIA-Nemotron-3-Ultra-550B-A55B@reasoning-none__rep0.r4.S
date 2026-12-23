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
    vpermq $0x91, %ymm2, %ymm3   # [a3,a0,a1,a2] per 128-bit lane
    vpaddq %ymm2, %ymm3, %ymm2
    # Step 2: add lane i-2 to lane i (shift right by 2 elements = 16 bytes)
    vpermq $0xee, %ymm2, %ymm3   # [a2,a3,a0,a1] per lane
    vpaddq %ymm2, %ymm3, %ymm2

    # Now ymm2 holds inclusive prefix sums within each 128-bit lane:
    # Low lane:  [s0, s1, s2, s3] where s3 = a0+a1+a2+a3
    # High lane: [t0, t1, t2, t3] where t0 = a4, t3 = a4+a5+a6+a7

    # Extract high lane to fix cross-lane dependency
    vextracti128 $1, %ymm2, %xmm3      # xmm3 = high 128 bits (t0,t1,t2,t3)
    # Extract low lane
    vextracti128 $0, %ymm2, %xmm2      # xmm2 = low 128 bits (s0,s1,s2,s3)

    # Broadcast s3 (last element of low lane) to all lanes of xmm4
    vpermq $0xff, %xmm2, %xmm4         # xmm4 = [s3,s3,s3,s3]

    # Add s3 to high lane
    vpaddq %xmm4, %xmm3, %xmm3         # xmm3 = [t0+s3, t1+s3, t2+s3, t3+s3]

    # Combine back to ymm2
    vinserti128 $0, %xmm2, %ymm2, %ymm2
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    # Store 4 results
    vmovdqu %ymm2, (%rdx)

    # Prepare running sum for next iteration: last element of stored vector (t3+s3)
    # It's the high 64 bits of xmm3 (index 3)
    vpermq $0xff, %xmm3, %xmm0         # broadcast xmm3[3] to all lanes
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
