.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorl    %ecx, %ecx          # rcx = loop index
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 lanes)

    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & ~3  (largest multiple of 4 <= n)

    cmpq    %rax, %rcx
    jge     .Lreduce

.Lmain_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lmain_loop

.Lreduce:
    # horizontally reduce ymm0 (4 doubles) into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Lrem_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lrem_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
