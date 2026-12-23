    .text
    .globl dot
    .type dot,@function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (vector)
    xorq    %rcx, %rcx              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax                # rax = n rounded down to multiple of 4
    cmpq    $0, %rax
    je      .Lscalar_init

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec_loop

    # horizontal reduce ymm0 into scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp     .Lscalar_loop_check

.Lscalar_init:
    vxorpd  %xmm0, %xmm0, %xmm0

.Lscalar_loop_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
