    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rcx, %rcx          # i = 0
    movq    %rdi, %rax
    andq    $-8, %rax           # n rounded down to multiple of 8
    cmpq    $8, %rdi
    jb      .Ltail_setup

.Lmain_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5

    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $8, %rcx
    cmpq    %rax, %rcx
    jb      .Lmain_loop

    vaddpd  %ymm1, %ymm0, %ymm0

    # horizontal reduce ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail_setup:
    vzeroupper

.Ltail_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    ret
    .size dot, .-dot
