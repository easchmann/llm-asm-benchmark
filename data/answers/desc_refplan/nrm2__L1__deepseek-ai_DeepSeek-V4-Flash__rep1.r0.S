    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # System V: rdi = n, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone_zero      # n <= 0 (though n >= 1 per spec, safe)

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0

    # vector loop count = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    jz      .Lscalar

    xorl    %ecx, %ecx            # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    # reduce ymm0 four lanes -> xmm0 low lane
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1         # [a,b,c,d] -> [b,b,d,d]? Actually no, use shufpd
    # Better: vshufpd $1, %xmm0, %xmm0, %xmm1  ; lanes a+c? We'll do:
    vshufpd $1, %xmm0, %xmm0, %xmm1   # xmm1 = [b, a, d, c]? Actually shuffle high/low
    # For doubles: [x0,x1] + [x2,x3]
    vaddpd  %xmm1, %xmm0, %xmm0   # now xmm0 = [x0+x2, x1+x3]
    vhaddpd %xmm0, %xmm0, %xmm0   # multiply? No, hadd for horizontal add
    # Actually simpler: 
    vpshufd $0x4e, %xmm0, %xmm1   # swap 64-bit lanes => [x1+x3, x0+x2]
    vaddsd  %xmm1, %xmm0, %xmm0   # low = (x0+x2)+(x1+x3)
    jmp     .Lscalar_start

.Lscalar_start:
    movq    %rax, %rcx            # i = vector_count

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
