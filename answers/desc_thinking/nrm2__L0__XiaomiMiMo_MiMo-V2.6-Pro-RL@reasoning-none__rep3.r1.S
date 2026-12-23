    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Argument 1 (rdi): long n
    # Argument 2 (rsi): const double *x

    vmovupd Mem_V_Zero, %ymm3     # Zero accumulator ymm3 (holds 4 doubles: p3, p2, p1, p0)

    # Constants
    .section .rodata
    .align 32
Mem_V_Zero: .zero 32
    Mem_V_Mask: 
    .quad 0x3FF0000000000000, 0, 0x3FF0000000000000, 0
    .text

    vmovupd Mem_V_Mask, %ymm0

    # --- Vector Loop: Process 4 elements at a time ---
    mov     %rdi, %rdx
    shr     $2, %rdx            # rdx = n / 4
    jz      .L_remainder        # If < 4 elements, go to scalar loop

    xor     %rcx, %rcx          # i = 0

.L_loop_vec:
    vmovupd (%rsi, %rcx, 8), %ymm2   # Load x[i]..x[i+3] into ymm2
    
    vandpd  %ymm0, %ymm2, %ymm2  # ymm2 = (p3, 0.0, p1, p0)

    vmulpd  %ymm2, %ymm2, %ymm2  # Square elements (p3 and 0 squared are p3 and 0)
    vaddpd  %ymm2, %ymm3, %ymm3  # Accumulate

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
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %rcx
    dec     %rax
    jnz     .L_loop_sca

.L_reduce:
    # --- Reduction ---
    # ymm3 now contains (Sum3, 0.0, Sum1, Sum0)

    vextractf128 $1, %ymm3, %xmm2  # xmm2 = (Sum3, 0.0)

    # xmm2+ymm3 quadrant
    vaddpd  %ymm3, %ymm3, %ymm3

    # 2. Add Sum3 to the low part
    vaddpd  %xmm2, %xmm3, %xmm3    # xmm3 = (Sum0 + 0.0, Sum1 + Sum3) => (Sum0, S13)
    
    # 3. Shuffle to align S13 with Sum0
    vshufpd $1, %xmm3, %xmm3, %xmm2 # xmm2 = (S13, Sum0)
    
    # 4. Add
    vaddsd  %xmm2, %xmm3, %xmm3    # xmm3 = S13 + Sum0 = Total Sum
    
    # --- Final Sqrt ---
    vsqrtsd %xmm3, %xmm3, %xmm0    # xmm0 = sqrt(Total Sum)

    vzeroupper
    ret
    .size nrm2, .-nrm2
