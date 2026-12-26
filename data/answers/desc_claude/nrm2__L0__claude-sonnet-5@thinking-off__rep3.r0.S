.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator vector (4 doubles)
    xorq %rax, %rax                 # i = 0

    movq %rdi, %rcx
    andq $-4, %rcx                  # rcx = n rounded down to multiple of 4
    testq %rcx, %rcx
    je .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rcx, %rax
    jb .Lvec_loop

.Ltail_setup:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    cmpq %rdi, %rax
    jge .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    incq %rax
    cmpq %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
