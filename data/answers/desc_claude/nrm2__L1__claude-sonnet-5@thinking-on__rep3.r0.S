.globl nrm2
.text
nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 x double)
    xorq    %rax, %rax            # index i = 0

    movq    %rdi, %rcx
    andq    $-4, %rcx             # rcx = n rounded down to multiple of 4

.vec_loop:
    cmpq    %rcx, %rax
    jge     .vec_done
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .vec_loop

.vec_done:
    # horizontal sum of ymm0 into xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.scalar_loop:
    cmpq    %rdi, %rax
    jge     .finish
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .scalar_loop

.finish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
