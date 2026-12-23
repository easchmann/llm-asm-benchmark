.text
.globl dot
.type dot, @function
dot:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return:
    #   xmm0 = double result

    vxorpd   %ymm2, %ymm2, %ymm2     # Vector accumulator (4 doubles) = 0
    xorpd    %xmm0, %xmm0            # Scalar accumulator = 0

    testq    %rdi, %rdi
    jle      .L_reduce               # n <= 0 (spec says n>=1, but safe guard)

    # --- Align x (rsi) to 32-byte boundary for aligned AVX loads (vmovapd) ---
    movq     %rsi, %rax
    andq     $31, %rax               # rax = misalignment in bytes (0-31)
    jz       .L_vec_loop             # Already aligned

    shrq     $3, %rax                # rax = number of misaligned elements (bytes / 8)
    movq     %rax, %r8               # r8 = alignment count
    cmpq     %rdi, %r8
    cmova    %rdi, %r8               # r8 = min(alignment_count, n)
    testq    %r8, %r8
    jz       .L_vec_loop

    movq     %r8, %rcx               # rcx = loop counter

.L_align_loop:
    movsd    (%rsi), %xmm3
    mulsd    (%rdx), %xmm3
    addsd    %xmm3, %xmm0
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    jnz      .L_align_loop

    subq     %r8, %rdi               # Decrease remaining n by alignment count processed

    # --- Vectorized Main Loop (4 doubles per iteration) ---
    # Requires rdi >= 4
.L_vec_loop:
    cmpq     $4, %rdi
    jl       .L_tail_loop

    vmovapd  (%rsi), %ymm0           # Load 4 doubles from x (aligned)
    vmovapd  (%rdx), %ymm1           # Load 4 doubles from y (aligned)
    vmulpd   %ymm1, %ymm0, %ymm0     # Multiply packed doubles
    vaddpd   %ymm0, %ymm2, %ymm2     # Accumulate in ymm2
    addq     $32, %rsi               # Advance pointers by 32 bytes (4 * 8)
    addq     $32, %rdx
    subq     $4, %rdi                # Decrement element count by 4
    jmp      .L_vec_loop

    # --- Scalar Tail Loop (0-3 remaining elements) ---
.L_tail_loop:
    testq    %rdi, %rdi
    jz       .L_reduce

    movsd    (%rsi), %xmm3
    mulsd    (%rdx), %xmm3
    addsd    %xmm3, %xmm0
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rdi
    jnz      .L_tail_loop

    # --- Horizontal Reduction of Vector Accumulator (ymm2) + Scalar (xmm0) ---
.L_reduce:
    # ymm2 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm2, %xmm3    # xmm3 = [s2, s3]
    vaddpd   %xmm3, %xmm2, %xmm2     # xmm2 = [s0+s2, s1+s3] (low 128 bits)
    vhaddpd  %xmm2, %xmm2, %xmm2     # xmm2 = [s0+s1+s2+s3, s0+s1+s2+s3]
    vaddsd   %xmm2, %xmm0, %xmm0     # Add scalar accumulator to total sum

    ret
