    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}

    xorq    %rax, %rax             # rax = loop index
    movq    %rdi, %rdx
    andq    $-4, %rdx              # rdx = n rounded down to multiple of 4

.Lvec_loop:
    cmpq    %rdx, %rax
    jge     .Lrem_loop
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Lrem_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
