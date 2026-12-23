.text
.globl nrm2
.type nrm2,@function
nrm2:
    # rdi = n, rsi = x
    xorq    %rax, %rax          # index i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    movq    %rdi, %rcx          # rcx = n

    cmpq    $4, %rcx
    jl      .Lremainder

    movq    %rcx, %rdx
    andq    $-4, %rdx           # rdx = n rounded down to multiple of 4

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lvec_loop

.Lremainder:
    # Horizontal-sum ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
