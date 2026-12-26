    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator (4 lanes)
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator (remainder)

    movq %rdi, %rcx              # rcx = n

    cmpq $4, %rcx
    jl .Lscalar_loop

.Lvector_loop:
    vmovupd 0(%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lvector_loop

.Lscalar_loop:
    testq %rcx, %rcx
    jz .Laccumulate
.Lscalar_loop_body:
    vmovsd 0(%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_loop_body

.Laccumulate:
    # Horizontal reduction of ymm0 -> single double in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # add low and high 128-bit lanes
    vhaddpd %xmm0, %xmm0, %xmm0  # horizontal add within 128 bits
    vaddsd %xmm4, %xmm0, %xmm0   # add scalar remainder sum

    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
