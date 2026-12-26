.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Save n in r8
    mov     r8, rdi

    # Initialize four vector accumulators
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    # If n < 16, skip vector loop
    cmp     rdi, 16
    jl      .Lscalar_only

    # Vector loop count = n / 16
    mov     rcx, rdi
    shr     rcx, 4

.Lvec_loop:
    # Load 4 vectors (16 doubles) from x and y
    vmovupd ymm4,  [rsi]
    vmovupd ymm5,  [rsi + 32]
    vmovupd ymm6,  [rsi + 64]
    vmovupd ymm7,  [rsi + 96]
    vmovupd ymm8,  [rdx]
    vmovupd ymm9,  [rdx + 32]
    vmovupd ymm10, [rdx + 64]
    vmovupd ymm11, [rdx + 96]

    # Multiply and accumulate
    vmulpd  ymm4,  ymm4,  ymm8
    vmulpd  ymm5,  ymm5,  ymm9
    vmulpd  ymm6,  ymm6,  ymm10
    vmulpd  ymm7,  ymm7,  ymm11

    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    add     rsi, 128
    add     rdx, 128
    dec     rcx
    jnz     .Lvec_loop

.Lreduce_vec:
    # Reduce the four vector accumulators to a single scalar in xmm0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    # Horizontal sum of the 4 doubles in ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd       xmm0, xmm0, xmm1
    vhaddpd      xmm0, xmm0, xmm0
    # xmm0 now holds the vector sum in low 64 bits

    # Process remainder elements (n % 16)
    mov     rcx, r8
    and     rcx, 15
    jz      .Ldone

    vxorpd  xmm1, xmm1, xmm1       # scalar remainder accumulator

.Lscalar_loop:
    vmovsd  xmm2, [rsi]
    vmulsd  xmm2, xmm2, [rdx]
    vaddsd  xmm1, xmm1, xmm2
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_loop

    vaddsd  xmm0, xmm0, xmm1       # add remainder to total

.Ldone:
    ret

.Lscalar_only:
    # Fallback for n < 16: pure scalar loop
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, rdi

.Lscalar_loop_only:
    vmovsd  xmm1, [rsi]
    vmulsd  xmm1, xmm1, [rdx]
    vaddsd  xmm0, xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_loop_only
    ret

.size dot, .-dot
