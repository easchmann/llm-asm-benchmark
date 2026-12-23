# nrm2 - Euclidean norm of a double-precision vector.
# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, result in xmm0.
# GNU assembler, AT&T syntax.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # %rax = full = number of elements processed 16-at-a-time (multiple of 16)
    mov     %rdi, %rax
    and     $-16, %rax
    # %rdx = remainder count, n - full, in [0, 15]
    mov     %rdi, %rdx
    sub     %rax, %rdx

    # zero the scalar (tail) accumulator and the four vector accumulators
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    xor     %ecx, %ecx                # %rcx = running element counter
    test    %rax, %rax
    je      .Ltail                    # no full vectors at all

.Lvec_loop:
    # step 1: square 4 doubles, accumulate into %ymm1
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    # step 2: next 4 doubles into %ymm2
    vmovupd 32(%rsi), %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    # step 3: next 4 doubles into %ymm3
    vmovupd 64(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    # step 4: next 4 doubles into %ymm4
    vmovupd 96(%rsi), %ymm8
    vmulpd  %ymm8, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4

    add     $128, %rsi                # 16 doubles = 128 bytes
    add     $16, %rcx
    cmp     %rax, %rcx
    jb      .Lvec_loop

.Ltail:
    # scalar tail: %rdx elements starting at current %rsi
    test    %rdx, %rdx
    je      .Lreduce
.Ltail_loop:
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm0
    add     $8, %rsi
    dec     %rdx
    jnz     .Ltail_loop

.Lreduce:
    # horizontally reduce each ymm accumulator to 128 bits
    vextractf128 $0x1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vextractf128 $0x1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vextractf128 $0x1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vextractf128 $0x1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    # combine the four xmm sums into one
    vaddpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    # bring the two 64-bit lanes together and add tail sum
    vunpckhpd %xmm1, %xmm1, %xmm5  # high lane of %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # low lane
    vaddsd  %xmm5, %xmm0, %xmm0

    # leave AVX state cleanly, then take the square root
    vzeroupper
    sqrtsd  %xmm0, %xmm0
    ret
    .size   nrm2, .-nrm2
