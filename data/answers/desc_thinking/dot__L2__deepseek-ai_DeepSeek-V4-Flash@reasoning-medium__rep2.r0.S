.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorps %ymm0, %ymm0, %ymm0   # accumulator = 0

    movq %rdi, %r8               # r8 = n
    shrq $2, %r8                 # r8 = n/4 (vector count)
    movq %rdi, %r9               # r9 = n
    andq $3, %r9                 # r9 = n%4 (remainder)

    testq %r8, %r8
    jz .Lremainder

.Lvectorloop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decl %r8
    jnz .Lvectorloop

    # horizontal add of vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lremainder:
    testq %r9, %r9
    jz .Ldone
.Lremainderloop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decl %r9
    jnz .Lremainderloop

.Ldone:
    ret

.size dot, .-dot
.section .note.GNU-stack,"",@progbits
