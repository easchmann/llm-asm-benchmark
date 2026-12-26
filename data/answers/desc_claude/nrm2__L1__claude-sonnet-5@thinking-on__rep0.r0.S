.globl nrm2
.text
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (also zeroes xmm0)
    xorq %rcx, %rcx              # i = 0
    movq %rdi, %r8                # r8 = n

    cmpq $4, %r8
    jl .Ltail_setup

.Lmain_loop:
    movq %r8, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp .Lmain_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    haddpd %xmm0, %xmm0          # sum both lanes into xmm0[0]

.Ltail_setup:
.Ltail_loop:
    cmpq %r8, %rcx
    jge .Ldone
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Ltail_loop

.Ldone:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
