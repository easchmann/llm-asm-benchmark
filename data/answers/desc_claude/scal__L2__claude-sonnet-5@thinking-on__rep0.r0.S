.globl scal
.type scal,@function
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}

    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of 4-double blocks
    xorq    %rax, %rax              # element index

.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lrem_start
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jmp     .Lvec_loop

.Lrem_start:
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Ldone2

.Lrem_loop:
    testq   %rcx, %rcx
    jz      .Ldone2
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .Lrem_loop

.Ldone2:
    vzeroupper
.Ldone:
    ret
