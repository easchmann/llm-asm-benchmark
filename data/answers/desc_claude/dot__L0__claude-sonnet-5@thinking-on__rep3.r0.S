    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xor     %rax, %rax          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 lanes)

    mov     %rdi, %rcx
    and     $-4, %rcx           # rcx = n rounded down to multiple of 4
    test    %rcx, %rcx
    jz      .Lremainder

.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lloop

.Lremainder:
    # horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Lscalar_loop:
    cmp     %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    ret

    .size dot, .-dot
