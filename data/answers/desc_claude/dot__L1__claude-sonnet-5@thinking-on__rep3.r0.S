    .text
    .globl dot
    .type dot,@function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator (4 doubles)
    xor %rax, %rax                  # index i = 0

    mov %rdi, %rcx
    and $-4, %rcx                   # rcx = n rounded down to multiple of 4
    test %rcx, %rcx
    je .Ltail

.Lvecloop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add $4, %rax
    cmp %rcx, %rax
    jl .Lvecloop

.Ltail:
    # horizontal-sum the 4 partial sums in ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalarloop:
    cmp %rdi, %rax
    jge .Ldone
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lscalarloop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
