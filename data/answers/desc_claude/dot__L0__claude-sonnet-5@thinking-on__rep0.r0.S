    .text
    .globl dot
    .type dot,@function
dot:
    # rdi = n, rsi = x, rdx = y
    xorl    %eax, %eax             # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0

    mov     %rdi, %rcx
    and     $-4, %rcx              # rcx = n rounded down to multiple of 4

.Lloop4:
    cmp     %rcx, %rax
    jge     .Lreduce
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lloop4

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 low = sum of the 4 partials

.Ltail:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
