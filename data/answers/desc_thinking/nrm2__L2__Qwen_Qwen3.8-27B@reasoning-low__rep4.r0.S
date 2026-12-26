    .globl nrm2
    .type nrm2, @function

nrm2:
    test rdi, rdi
    je .Lzero

    vpxor ymm0, ymm0, ymm0      # 4-wide accumulator = 0
    vpxor xmm1, xmm1, xmm1      # scalar tail accumulator = 0

    # Main loop: process 4 doubles per iteration
    mov rcx, rdi
    shr rcx, 2
    jz .Ltail

.Lloop:
    vmovupd ymm2, (rsi)
    vmulpd  ymm2, ymm2, ymm2
    vaddpd  ymm0, ymm0, ymm2
    add rsi, 32
    dec rcx
    jnz .Lloop

.Ltail:
    # Handle remaining 0-3 elements with scalar ops
    mov rcx, rdi
    and rcx, 3
    jz .Lhsum

.Ltail_loop:
    vmovsd  xmm2, (rsi)
    vmulsd  xmm2, xmm2, xmm2
    vaddsd  xmm1, xmm1, xmm2
    add rsi, 8
    dec rcx
    jnz .Ltail_loop

.Lhsum:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 xmm2, ymm0, 1       # xmm2 = [c, d]
    vaddpd     xmm0, xmm0, xmm2     # xmm0 = [a+c, b+d]
    vshufpd    xmm2, xmm0, xmm0, 1  # xmm2 = [b+d, b+d]
    vaddsd     xmm0, xmm0, xmm2     # xmm0 = [a+b+c+d, ...]

    # Add scalar tail contribution
    vaddsd xmm0, xmm0, xmm1

    vsqrtsd xmm0, xmm0, xmm0
    ret

.Lzero:
    vpxor xmm0, xmm0, xmm0
    ret

    .size nrm2, .-nrm2
