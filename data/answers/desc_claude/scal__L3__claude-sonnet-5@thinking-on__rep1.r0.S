    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}

    movq    %rdi, %rdx
    andq    $~3, %rdx              # rdx = n rounded down to multiple of 4
    xorq    %rax, %rax

.Lvec_loop:
    cmpq    %rdx, %rax
    jge     .Lscalar
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
