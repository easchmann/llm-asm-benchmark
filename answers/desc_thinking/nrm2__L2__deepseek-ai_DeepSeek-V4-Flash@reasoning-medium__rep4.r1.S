.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0

    cmpq $4, %rdi
    jb .Lhandle_remainder

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lloop4

.Lhandle_remainder:
    testq %rdi, %rdi
    jz .Lreduce

    cmpq $2, %rdi
    jb .Lhandle_one
    vmovupd (%rsi), %xmm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $16, %rsi
    subq $2, %rdi

.Lhandle_one:
    testq %rdi, %rdi
    jz .Lreduce
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddpd %ymm1, %ymm0, %ymm0

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
