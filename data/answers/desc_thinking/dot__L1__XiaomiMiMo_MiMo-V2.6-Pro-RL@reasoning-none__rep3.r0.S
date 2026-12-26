    .globl dot
    .type dot, @function
    .text
    .p2align 4
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)

    vpxor   ymm0, ymm0, ymm0        # ymm0: Accumulator A (4 doubles, u[0:3])
    vpxor   ymm1, ymm1, ymm1        # ymm1: Accumulator B (4 doubles, u[4:7])
    vzeroupper                      # Clear upper bits (safety)

1:
    cmp     $8, %rdi                # Check if we have at least 8 elements
    jl      .less_than_8

    # Process 8 doubles per iteration (2 AVX instructions worth)
    vmovupd ymm2, (%rsi)            # Load x[0:3]
    vmovupd ymm3, 32(%rsi)          # Load x[4:7]
    vmovupd ymm4, (%rdx)            # Load y[0:3]
    vmovupd ymm5, 32(%rdx)          # Load y[4:7]

    vfmadd231pd ymm0, ymm2, ymm4    # acc_A += x[0:3] * y[0:3]
    vfmadd231pd ymm1, ymm3, ymm5    # acc_B += x[4:7] * y[4:7]

    add     $64, %rsi               # x += 8
    add     $64, %rdx               # y += 8
    sub     $8, %rdi                # n -= 8
    jmp     1b

.less_than_8:
    # Handle remaining elements
    test    %rdi, %rdi
    jz      .reduce_loop

    cmp     $4, %rdi
    jl      .less_than_4

    # Process 4 doubles tail
    vmovupd ymm2, (%rsi)            # Load x[0:3]
    vmovupd ymm4, (%rdx)            # Load y[0:3]
    vfmadd231pd ymm0, ymm2, ymm4    # acc_A += x[0:3] * y[0:3]

    add     $32, %rsi               # x += 4
    add     $32, %rdx               # y += 4
    sub     $4, %rdi                # n -= 4

.less_than_4:
    # Handle final 3 elements
    test    %rdi, %rdi
    jz      .reduce_loop

    # We need to handle 1, 2, or 3 doubles here.
    # We perform three multiply-add operations with a mask.
    # For 1 element: Load 3, Multiply 3, Add 0 (masked out x[i], but we garbage collect unused math).
    # Actually, it is safer to just do masked loads/multiplies.
    # Since we don't know if it's 1, 2, or 3, we load 3 and mask the FMA.
    
    # masks: 0xFFFFFFFFFFFFFFFF for true, 0x0 for false.
    # We cannot easily mask FMA with standard SSE/AVX without AVX512, 
    # but we can rely on reading valid memory (since arrays have n elements) 
    # but we must not add garbage to the sum.
    # Strategy: Branch for 1, 2, or 3.

    cmp     $3, %rdi
    jl      .less_than_3

    # Case n == 3 (rem)
    vmovsd  xmm2, (%rsi)            # x[0]
    vmovsd  xmm3, 8(%rsi)           # x[1]
    vmovsd  xmm4, 16(%rsi)          # x[2]
    vmovsd  xmm5, (%rdx)            # y[0]
    vmovsd  xmm6, 8(%rdx)           # y[1]
    vmovsd  xmm7, 16(%rdx)          # y[2]
    
    vmulsd  xmm2, xmm2, xmm5        # x[0]*y[0]
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm3, xmm3, xmm6        # x[1]*y[1]
    vaddsd  xmm0, xmm0, xmm3
    vmulsd  xmm4, xmm4, xmm7        # x[2]*y[2]
    vaddsd  xmm0, xmm0, xmm4
    jmp     .reduce_loop

.less_than_3:
    cmp     $2, %rdi
    jl      .case_1

    # Case n == 2 (rem)
    vmovupd xmm2, (%rsi)            # x[0:1]
    vmovupd xmm4, (%rdx)            # y[0:1]
    vmulpd  xmm2, xmm2, xmm4        # x[0:1]*y[0:1]
    vaddpd  xmm2, xmm2, xmm20       # (Cheap trick to fold sum) NO, just hadd
    vhaddpd xmm2, xmm2, xmm2        # x0*y0 + x1*y1 in low lane
    vaddsd  xmm0, xmm0, xmm2
    jmp     .reduce_loop

.case_1:
    # Case n == 1 (rem)
    vmovsd  xmm2, (%rsi)            # x[0]
    vmovsd  xmm4, (%rdx)            # y[0]
    vmulsd  xmm2, xmm2, xmm4        # x[0]*y[0]
    vaddsd  xmm0, xmm0, xmm2

.reduce_loop:
    # Horizontal sum of ymm0 (A) and ymm1 (B)
    
    # 1. Extract ymm1 (B) lower/higher 128 bits and add to xmm0 (A lower)
    vextracti128 xmm3, ymm1, 1      # ymm1[128:255] -> xmm3
    vaddpd  xmm0, xmm0, xmm3        # xmm0 = A_low + B_high
    
    # 2. Add xmm0 (partial A+partial B) with untouched B_low (ymm1[0:127])
    vperm2f128 ymm4, ymm1, ymm1, 0x00 # Move ymm1 low to ymm4 low (or just vaddpd with extracted)
    # Actually standard extraction is safer:
    vextracti128 xmm3, ymm1, 0      # ymm1[0:127] -> xmm3
    vaddpd  xmm0, xmm0, xmm3        # Now xmm0 contains sums of A_low, B_low, B_high
                                    # Missing: A_high
    
    # 3. Add A_high (ymm0 original)
    vextracti128 xmm3, ymm0, 1      # This is wrong, ymm0 was modified.
    # Recover original A_high? No, we modified ymm0?
    # Let's fix the reduction logic to be non-destructive or cleaner.

    # Clean Reduction:
    # sum = sum(ymm0) + sum(ymm1)
    
    # Reduce ymm1 to xmm3
    vextractf128 xmm3, ymm1, 1      # xmm3 = ymm1[high]
    vaddpd  xmm3, xmm3, ymm1        # xmm3 = ymm1[high] + ymm1[low]
    vhaddpd xmm3, xmm3, xmm3        # xmm3 = sum(ymm1)

    # Reduce ymm0 to xmm2
    vextractf128 xmm2, ymm0, 1      # xmm2 = ymm0[high]
    vaddpd  xmm2, xmm2, ymm0        # xmm2 = ymm0[high] + ymm0[low]
    vhaddpd xmm2, xmm2, xmm2        # xmm2 = sum(ymm0)

    # Final Sum
    vaddsd  xmm0, xmm2, xmm3        # xmm0 = sum(ymm0) + sum(ymm1)
    
    ret
