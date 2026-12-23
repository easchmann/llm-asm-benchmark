.text
.globl nrm2
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # 4-lane accumulator for large chunks
    vxorpd %xmm2, %xmm2, %xmm2      # scalar accumulator for the remainder

    cmpq $4, %rdi
    jl .Lscalar

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lloop4

.Lscalar:
    testq %rdi, %rdi
    jz .Lreduce
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    addq $8, %rsi
    decq %rdi
    jnz .Lscalar_loop

.Lreduce:
    # combine the 4 lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper two partial sums
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a, b]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [b, b]
    vaddsd %xmm1, %xmm0, %xmm0      # low 64 = a + b
    vaddsd %xmm2, %xmm0, %xmm0      # add scalar remainder sum

    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
