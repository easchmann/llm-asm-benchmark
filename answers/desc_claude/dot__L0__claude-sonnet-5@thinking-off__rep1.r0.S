.globl dot
.type dot,@function

dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0        # scalar accumulator (fallback)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator 1

    xorq    %rcx, %rcx          # i = 0
    movq    %rdi, %rax
    cmpq    $8, %rax
    jl      .Ltail_setup

    movq    %rax, %r8
    andq    $-8, %r8            # r8 = n rounded down to multiple of 8

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm3
    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmovupd 32(%rdx,%rcx,8), %ymm6

    vfmadd231pd %ymm5, %ymm3, %ymm1
    vfmadd231pd %ymm6, %ymm4, %ymm2

    addq    $8, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

    vaddpd  %ymm2, %ymm1, %ymm1

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail_setup:
    vzeroupper

.Ltail_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    ret

.size dot, .-dot
