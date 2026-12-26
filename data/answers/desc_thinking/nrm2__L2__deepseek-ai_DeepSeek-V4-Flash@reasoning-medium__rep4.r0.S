.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0       # accumulator = 0

    # Main loop: process 4 doubles at a time
    cmpq $4, %rdi
    jb .Lhandle_remainder

.Lloop4:
    vmovupd (%rsi), %ymm1            # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1       # square each
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    addq $32, %rsi                   # advance by 4*8 bytes
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lloop4

.Lhandle_remainder:
    testq %rdi, %rdi
    jz .Lreduce

    # Process 2 doubles if n >= 2
    cmpq $2, %rdi
    jb .Lhandle_one
    vmovupd (%rsi), %xmm1            # load 2 doubles
    vmulpd %xmm1, %xmm1, %xmm1       # square each
    vaddpd %xmm1, %xmm0, %xmm0       # add to low 128-bit lane of ymm0
    addq $16, %rsi
    subq $2, %rdi

.Lhandle_one:
    testq %rdi, %rdi
    jz .Lreduce
    vmovsd (%rsi), %xmm1             # load 1 double
    vmulsd %xmm1, %xmm1, %xmm1       # square
    vaddsd %xmm1, %xmm0, %xmm0       # add to low double

.Lreduce:
    # Reduce 4 accumulators in ymm0 to a single double
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits -> xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = low + high (2 doubles)
    vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = upper double of xmm0
    vaddsd %xmm1, %xmm0, %xmm0       # low = sum of the two doubles
    vsqrtsd %xmm0, %xmm0, %xmm0      # sqrt
    ret
.size nrm2, .-nrm2
