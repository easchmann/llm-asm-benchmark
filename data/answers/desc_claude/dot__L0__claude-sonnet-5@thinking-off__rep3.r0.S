.globl dot
.type dot,@function

dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0        # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator
    xorq    %rax, %rax          # i = 0

    cmpq    $4, %rdi
    jl      .Ltail_setup

    movq    %rdi, %rcx
    andq    $-4, %rcx           # rcx = n rounded down to multiple of 4

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvec_loop

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0

.Ltail_setup:
    cmpq    %rdi, %rax
    jge     .Ldone

.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
