    .text
    .globl  dot
    .type   dot, @function

dot:
    # n in rdi, x in rsi, y in rdx
    # If n < 4, skip vector part
    cmp     $4, %rdi
    jl      .Lscalar_only

    # Vector part setup
    mov     %rdi, %rax
    and     $-4, %rax           # rax = n & -4 (largest multiple of 4 <= n)
    xor     %ecx, %ecx          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %ecx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Reduce 4 lanes in ymm0 to one scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = lower 128 + upper 128 (lanes 0+2, 1+3)
    vmovapd %xmm0, %xmm1            # copy
    vunpckhpd %xmm1, %xmm0, %xmm1   # xmm1 = lane 1 (high) of each pair? Actually, use better method:
    # Better: use hadd
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = lane0+lane1, xmm0[1] = lane2+lane3
    vmovsd  %xmm0, %xmm1            # copy low
    vaddsd  %xmm1, %xmm0, %xmm0     # add low and high

    # Now xmm0 contains scalar sum of vector part
    jmp     .Lscalar_loop

.Lscalar_only:
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %ecx, %ecx

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %ecx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
