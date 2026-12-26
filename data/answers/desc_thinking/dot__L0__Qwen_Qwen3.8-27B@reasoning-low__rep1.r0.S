    .text
    .globl dot
    .type dot, @function
dot:
    push r12
    push r13
    push r14

    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = x
    mov r14, rdx          # r14 = y

    vpxor ymm1, ymm1, ymm1   # ymm1 = 0 (AVX2 accumulator)
    xorps xmm0, xmm0          # xmm0 = 0 (scalar remainder accumulator)

    mov rcx, r12
    shr rcx, 2               # rcx = n / 4 (main loop iterations)
    and r12, 3               # r12 = n % 4 (remainder)

    .align 16
.Lmain_loop:
    vmovupd ymm0, (r13)
    vmulpd  ymm0, ymm0, (r14)
    vaddpd  ymm1, ymm1, ymm0
    add r13, 32
    add r14, 32
    dec rcx
    jnz .Lmain_loop

.Lscalar_loop:
    test r12, r12
    jz .Lreduce
    vmovsd  xmm2, (r13)
    vmulsd  xmm2, xmm2, (r14)
    vaddsd  xmm0, xmm0, xmm2
    add r13, 8
    add r14, 8
    dec r12
    jmp .Lscalar_loop

.Lreduce:
    # Reduce ymm1 [e0, e1, e2, e3] to scalar sum
    vextractf128 xmm2, ymm1, 1   # xmm2 = [e2, e3]
    vextractf128 xmm3, ymm1, 0   # xmm3 = [e0, e1]
    vaddpd       xmm3, xmm3, xmm2 # xmm3 = [e0+e2, e1+e3]
    vshufpd      xmm2, xmm3, xmm3, 5 # xmm2 = [e1+e3, e0+e2]
    vaddpd       xmm3, xmm3, xmm2 # xmm3 = [total, total]
    vaddsd       xmm0, xmm0, xmm3

    pop r14
    pop r13
    pop r12
    ret

    .size dot, .-dot
