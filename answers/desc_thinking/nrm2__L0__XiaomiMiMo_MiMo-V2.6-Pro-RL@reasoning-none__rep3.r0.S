    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Argument 1 (rdi): long n
    # Argument 2 (rsi): const double *x

    vpxor   ymm1, ymm1, ymm1    # Zero accumulator ymm1 (holds 4 doubles: p3, p2, p1, p0)

    # --- Cleanup Loop: Process 4 elements at a time ---
    mov     %rdi, %rdx
    shr     $2, %rdx            # rdx = n / 4
    jz      .L_remainder        # If < 4 elements, go to scalar loop

    # Sign mask in xmm0 (1, 1, 1, 1) to clear upper lane of ymm0
    # Constants:
    #   0x3FF0000000000000 is 1.0 as double (bits 62-52 are 0x3FF)
    mov     $0x3FF0000000000000, %rax
    vmovq   %rax, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm0  # xmm0 = (1.0, 1.0)

    xor     %rcx, %rcx          # i = 0

.L_loop_vec:
    vmovupd (%rsi, %rcx, 8), %ymm2   # Load x[i]..x[i+3] into ymm2
    
    # Clear bits 127:64 of the ymm register
    # ANDPD masks upper 128 bits with itself (no change) and lower 128 with xmm0 (masks 127:64 with 0)
    vandpd  %ymm0, %ymm2, %ymm2  # ymm2 = (p3, 0.0, p1, p0)

    vmulpd  %ymm2, %ymm2, %ymm2  # Square elements (p3 and 0 squared are p3 and 0)
    vaddpd  %ymm2, %ymm1, %ymm1  # Accumulate

    add     $4, %rcx
    cmp     %rdx, %rcx
    jb      .L_loop_vec

.L_remainder:
    # --- Scalar Loop: Process remaining elements ---
    mov     %rdi, %rax
    and     $3, %rax            # rax = n % 4
    jz      .L_reduce           # No remainder elements

.L_loop_sca:
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %rcx
    dec     %rax
    jnz     .L_loop_sca

.L_reduce:
    # --- Reduction ---
    # ymm1 now contains (Sum3, 0.0, Sum1, Sum0)
    # We need to sum: Sum0 + Sum1 + Sum3
    
    # 1. Extract the top lane (Sum3) from ymm1 into xmm2
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = (Sum3, 0.0)
    
    # 2. Add Sum3 to the low part
    vaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = (Sum0 + 0.0, Sum1 + Sum3) => (Sum0, S13)
    
    # 3. Shuffle to align S13 with Sum0
    vshufpd $1, %xmm1, %xmm1, %xmm2 # xmm2 = (S13, Sum0)
    
    # 4. Add
    vaddsd  %xmm2, %xmm1, %xmm1    # xmm1 = S13 + Sum0 = Total Sum
    
    # --- Final Sqrt ---
    vsqrtsd %xmm1, %xmm1, %xmm0    # xmm0 = sqrt(Sum)
    
    vzeroupper
    ret
    .size nrm2, .-nrm2
