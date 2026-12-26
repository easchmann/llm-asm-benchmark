    .globl dot
    .text
    .p2align 4
dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Returns in xmm0

    # Split n into main loop (multiple of 16) and remainder
    mov     rax, rdi
    and     rax, -16
    sub     rdi, rax            # rdi = remainder (0..15)
    mov     rcx, rax            # rcx = elements for main loop

    # Initialize 4 vector accumulators to zero
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    # Main loop: process 16 doubles per iteration
    # 4 groups of 4, each accumulating into a separate register
.Lmain_loop:
    vmulpd  ymm4, (rsi), ymmword [rdx]
    vaddpd  ymm0, ymm0, ymm4

    vmulpd  ymm4, 32(rsi), ymmword [rdx+32]
    vaddpd  ymm1, ymm1, ymm4

    vmulpd  ymm4, 64(rsi), ymmword [rdx+64]
    vaddpd  ymm2, ymm2, ymm4

    vmulpd  ymm4, 96(rsi), ymmword [rdx+96]
    vaddpd  ymm3, ymm3, ymm4

    add     rsi, 128
    add     rdx, 128
    sub     rcx, 16
    jne     .Lmain_loop

    # Horizontal sum: reduce 16 partial sums to a single scalar
    # ymm0 = [u0, u1, u2, u3] after combining all 4 accumulators
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3

    # Fold upper 128 bits into lower 128 bits
    movapd  ymm1, ymm0
    psrldq  $8, %ymm1           # ymm1 = [u2, u3, 0, 0]
    vaddpd  ymm0, ymm0, ymm1   # ymm0 = [u0+u2, u1+u3, u2, u3]

    movsd   xmm0, ymm0          # xmm0 = [u0+u2, u1+u3]

    # Fold upper 64 bits into lower 64 bits
    movapd  xmm1, xmm0
    psrldq  $8, %xmm1           # xmm1 = [u1+u3, 0]
    addsd   xmm0, xmm1          # xmm0 = [u0+u1+u2+u3, ...]

    # Handle remainder (0..15 elements) with scalar ops
    test    rdi, rdi
    jz      .Ldone

.Lremainder:
    movsd   xmm1, (rsi)
    mulsd   xmm1, (rdx)
    addsd   xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     rdi
    jnz     .Lremainder

.Ldone:
    ret
