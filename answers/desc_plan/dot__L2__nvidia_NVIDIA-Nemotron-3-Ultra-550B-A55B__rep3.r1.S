.code64
.arch avx2

.section .text
.globl dot
.type dot, @function
dot:
    # Input:  RDI = n (long), RSI = x (const double*), RDX = y (const double*)
    # Return: XMM0 = dot product (double)

    # Compute vector count (n/4) and scalar remainder (n%4)
    mov     rax, rdi            # rax = n
    mov     rcx, rax
    shr     rcx, 2              # rcx = n / 4 (number of YMM vectors)
    and     rax, 3              # rax = n % 4 (scalar remainder)
    mov     r8, rax             # r8 = scalar remainder (save for tail)

    # Split vector count into main loop iterations (4 vectors/iter) and vector remainder
    mov     rax, rcx            # rax = vector count
    shr     rax, 2              # rax = main loop iteration count (each does 4 vectors = 16 doubles)
    and     rcx, 3              # rcx = vector remainder (0..3 vectors)

    # Zero four accumulators for ILP
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    test    rax, rax
    jz      .Lvector_remainder

.Lvector_loop:
    # Load 4 vectors (16 doubles) from x
    vmovupd ymm4, [rsi]
    vmovupd ymm5, [rsi + 32]
    vmovupd ymm6, [rsi + 64]
    vmovupd ymm7, [rsi + 96]

    # Multiply with corresponding y vectors
    vmulpd  ymm4, ymm4, [rdx]
    vmulpd  ymm5, ymm5, [rdx + 32]
    vmulpd  ymm6, ymm6, [rdx + 64]
    vmulpd  ymm7, ymm7, [rdx + 96]

    # Accumulate into 4 independent sums
    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    # Advance pointers by 128 bytes (16 doubles)
    add     rsi, 128
    add     rdx, 128

    dec     rax
    jnz     .Lvector_loop

.Lvector_remainder:
    # Handle 0..3 remaining full vectors (each 4 doubles)
    test    rcx, rcx
    jz      .Lhorizontal_reduce

    vxorpd  ymm4, ymm4, ymm4    # single accumulator for remainder

.Lvec_rem_loop:
    vmovupd ymm5, [rsi]
    vmulpd  ymm5, ymm5, [rdx]
    vaddpd  ymm4, ymm4, ymm5
    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvec_rem_loop

    vaddpd  ymm0, ymm0, ymm4    # merge remainder into main accumulator

.Lhorizontal_reduce:
    # Combine four YMM accumulators into ymm0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    # Reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 xmm1, ymm0, 1  # high 128 bits
    vaddpd       xmm0, xmm0, xmm1
    vhaddpd      xmm0, xmm0, xmm0
    vhaddpd      xmm0, xmm0, xmm0
    # Result now in low 64 bits of xmm0

.Lscalar_loop:
    # Handle 0..3 remaining scalar elements
    test    r8, r8
    jz      .Ldone

    mov     rcx, r8
.Lscalar_iter:
    movsd   xmm1, [rsi]
    mulsd   xmm1, [rdx]
    addsd   xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_iter

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
