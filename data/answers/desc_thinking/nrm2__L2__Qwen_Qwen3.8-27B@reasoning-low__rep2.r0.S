    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    ; rdi = n, rsi = x
    ; Returns result in xmm0

    mov     rax, rdi
    mov     rcx, rdi
    and     rcx, 3            ; rcx = n % 4 (remainder count)
    shr     rdi, 2            ; rdi = n / 4 (main loop iterations)

    ; Zero AVX accumulator (4 double lanes)
    vxorps  ymm0, ymm0, ymm0

    ; Main loop: process 4 doubles per iteration
    test    rdi, rdi
    jz      .Lremainder

.Lloop:
    vmovupd ymm4, (rsi)
    vmulpd  ymm4, ymm4, ymm4
    vaddpd  ymm0, ymm0, ymm4
    add     rsi, 32
    dec     rdi
    jnz     .Lloop

.Lremainder:
    ; Reduce ymm0 = [a, b, c, d] to scalar (a+c) + (b+d)
    vextractf128 xmm1, ymm0, 1        ; xmm1 = [c, d]
    vaddpd     xmm0, xmm0, xmm1       ; xmm0 = [a+c, b+d]
    vshufpd    xmm1, xmm0, xmm0, 1    ; xmm1 = [b+d, a+c]
    vaddsd     xmm0, xmm0, xmm1       ; xmm0 = (a+c) + (b+d)

    ; Process remaining 0–3 elements with scalar SSE
    test    rcx, rcx
    jz      .Lsqrt

.Lrem:
    movsd   xmm2, (rsi)
    addsd   xmm2, (rsi)               ; xmm2 = x[i] * x[i]
    add     rsi, 8
    vaddsd  xmm0, xmm0, xmm2
    dec     rcx
    jnz     .Lrem

.Lsqrt:
    vsqrtsd xmm0, xmm0, xmm0
    ret

    .size nrm2, .-nrm2
