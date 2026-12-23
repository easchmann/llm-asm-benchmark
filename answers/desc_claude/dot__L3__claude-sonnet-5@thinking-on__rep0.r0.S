    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xor     %eax, %eax             # rax = loop index i = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0

    mov     %rdi, %rcx             # rcx = n (total count)
    mov     %rcx, %r8
    and     $-4, %r8               # r8 = n rounded down to multiple of 4

.Lvec_loop:
    cmp     %r8, %rax
    jge     .Lreduce

    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rax
    jmp     .Lvec_loop

.Lreduce:
    # horizontal-sum ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmp     %rcx, %rax
    jge     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
