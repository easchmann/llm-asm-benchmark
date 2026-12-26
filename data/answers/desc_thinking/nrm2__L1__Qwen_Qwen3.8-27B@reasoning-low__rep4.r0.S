    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    vpxor   ymm0, ymm0, ymm0       # accumulator = 0

    mov     rax, rdi
    and     rax, $3                 # rax = n % 4 (remainder count)

    mov     rcx, rdi
    and     rcx, $-4                # rcx = n & ~3 (multiple of 4)

.Lmain_loop:
    test    rcx, rcx
    jle     .Lremainder
    vmovupd ymm1, (rsi)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    add     rsi, $32
    sub     rcx, $4
    jmp     .Lmain_loop

.Lremainder:
    # Horizontally sum ymm0 into xmm0
    vextractf128 xmm1, ymm0, $1
    vaddpd    xmm0, xmm0, xmm1
    vshufpd   xmm1, xmm0, xmm0, $1
    vaddpd    xmm0, xmm0, xmm1
    # xmm0[0] now holds the sum of all accumulated squares

    # Handle remaining 0-3 elements with scalar SSE2
    test    rax, rax
    jz      .Lsqrt

.Lrem_loop:
    vmulsd  xmm1, (rsi), (rsi)
    vaddsd  xmm0, xmm0, xmm1
    add     rsi, $8
    dec     rax
    jnz     .Lrem_loop

.Lsqrt:
    vsqrtsd xmm0, xmm0, xmm0
    ret

    .size nrm2, .-nrm2
