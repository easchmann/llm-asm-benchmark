# nrm2 - Euclidean norm of a double-precision vector.
# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, result in xmm0.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # rax = full = number of elements processed 16-at-a-time (multiple of 16)
    mov     rax, rdi
    and     rax, $-16
    # rdx = remainder count, n - full, in [0, 15]
    mov     rdx, rdi
    sub     rdx, rax

    # zero the scalar (tail) accumulator and the four vector accumulators
    vxorpd  xmm0, xmm0, xmm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3
    vxorpd  ymm4, ymm4, ymm4

    xor     ecx, ecx                # rcx = running element counter
    test    rax, rax
    je      .Ltail                  # no full vectors at all

.Lvec_loop:
    # step 1: square 4 doubles, accumulate into ymm1
    vmovupd ymm5, [rsi]
    vmulpd  ymm5, ymm5, ymm5
    vaddpd  ymm1, ymm1, ymm5
    # step 2: next 4 doubles into ymm2
    vmovupd ymm6, [rsi+32]
    vmulpd  ymm6, ymm6, ymm6
    vaddpd  ymm2, ymm2, ymm6
    # step 3: next 4 doubles into ymm3
    vmovupd ymm7, [rsi+64]
    vmulpd  ymm7, ymm7, ymm7
    vaddpd  ymm3, ymm3, ymm7
    # step 4: next 4 doubles into ymm4
    vmovupd ymm8, [rsi+96]
    vmulpd  ymm8, ymm8, ymm8
    vaddpd  ymm4, ymm4, ymm8

    add     rsi, 128                # 16 doubles = 128 bytes
    add     rcx, 16
    cmp     rcx, rax
    jb      .Lvec_loop

.Ltail:
    # scalar tail: rdx elements starting at current rsi
    test    rdx, rdx
    je      .Lreduce
.Ltail_loop:
    movsd   xmm5, [rsi]
    mulsd   xmm5, xmm5
    addsd   xmm0, xmm5
    add     rsi, 8
    dec     rdx
    jnz     .Ltail_loop

.Lreduce:
    # horizontally reduce each ymm accumulator to 128 bits
    vextractf128 xmm5, ymm1, $1
    vaddpd  xmm1, xmm1, xmm5
    vextractf128 xmm5, ymm2, $1
    vaddpd  xmm2, xmm2, xmm5
    vextractf128 xmm5, ymm3, $1
    vaddpd  xmm3, xmm3, xmm5
    vextractf128 xmm5, ymm4, $1
    vaddpd  xmm4, xmm4, xmm5
    # combine the four xmm sums into one
    vaddpd  xmm1, xmm1, xmm2
    vaddpd  xmm3, xmm3, xmm4
    vaddpd  xmm1, xmm1, xmm3
    # bring the two 64-bit lanes together and add tail sum
    vunpckhpd xmm5, xmm1, xmm1     # high lane of xmm1
    vaddsd  xmm0, xmm0, xmm1       # low lane
    vaddsd  xmm0, xmm0, xmm5

    # leave AVX state cleanly, then take the square root
    vzeroupper
    sqrtsd  xmm0, xmm0
    ret
    .size   nrm2, .-nrm2
