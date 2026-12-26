    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorps %xmm0, %xmm0          # accumulate sum in xmm0 (low part)
    xorps %xmm1, %xmm1          # high part of sum (for 4-wide)
    xorps %xmm2, %xmm2          # high part for 8-wide

    # if n < 8, skip vectorized loop
    cmp $8, %rdi
    jl .Lscalar

    # vectorized 8-wide loop (AVX2)
    mov %rdi, %rax
    and $-8, %rax               # 8-aligned count
    xor %ecx, %ecx
.Lvec8:
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $8, %rcx
    cmp %rax, %rcx
    jl .Lvec8

    # Reduce 8-wide down to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # merge into accumulator xmm0
    vaddsd %xmm2, %xmm0, %xmm0

    # handle remaining elements
    mov %rdi, %rax
    and $7, %rax                # remainder count (0..7)
    test %rax, %rax
    jz .Ldone

    # set pointer to start of remainder
    lea (%rsi,%rcx,8), %rsi

.Lscalar:
    # scalar loop for remaining or entire (if n < 8)
    xorps %xmm1, %xmm1          # sum accumulator
.Lloop:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    dec %rdi
    jnz .Lloop

    vaddsd %xmm1, %xmm0, %xmm0

.Ldone:
    # sqrt
    sqrtsd %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
