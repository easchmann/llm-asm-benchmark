    .text
    .globl  dot
    .type   dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # we will use ymm registers for 4 doubles at a time
    xor     %eax, %eax              # clear eax for index
    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0

    # check if n >= 4
    cmp     $4, %rdi
    jl      .Ltail_loop

    # process 4 at a time
    .Lloop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rax
        cmp     %rax, %rdi          # if index < n?
        jg      .Lloop4

    # horizontal add the accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Handle tail (1-3 elements)
.Ltail_loop:
    cmp     %rax, %rdi
    jle     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
