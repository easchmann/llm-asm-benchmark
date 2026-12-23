    .text
    .globl nrm2
    .type nrm2, @function
    .size nrm2, . - nrm2

nrm2:
    # rdi = n, rsi = x
    # Compute sum of squares, then return sqrt(sum) in xmm0

    mov     rax, rdi              # rax = n
    shr     rax, 2                # rax = n / 4 (AVX loop iterations)
    mov     rcx, rdi              # rcx = n
    and     rcx, 3                # rcx = n % 4 (scalar remainder)

    vpxor   ymm0, ymm0, ymm0     # zero 256-bit accumulator

    # Main AVX loop: process 4 doubles per iteration
.Lavx_loop:
    vmovupd ymm1, (rsi)           # load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm1     # square each element
    vaddpd  ymm0, ymm0, ymm1     # accumulate into ymm0
    add     rsi, 32              # advance pointer by 4 * 8 bytes
    dec     rax
    jnz     .Lavx_loop

    # Reduce 256-bit accumulator to 128-bit, then to scalar
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper half [c, d]
    vaddpd     xmm0, xmm0, xmm1  # xmm0 = [a+c, b+d]
    movhlps    xmm1, xmm0        # xmm1 = [b+d, b+d]
    vaddpd     xmm0, xmm0, xmm1  # xmm0 = [a+b+c+d, a+b+c+d]

    # Scalar loop for the remaining 0-3 elements
.Lscalar_loop:
    test    rcx, rcx
    jz      .Ldone
    vmovsd  xmm2, (rsi)          # load 1 double
    vmulsd  xmm2, xmm2, xmm2     # square
    vaddsd  xmm0, xmm0, xmm2     # add to lower 64 bits of xmm0
    add     rsi, 8
    dec     rcx
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd xmm0, xmm0, xmm0     # result = sqrt(sum)
    vzeroupper                    # clear upper YMM bits before returning to SSE context
    ret
