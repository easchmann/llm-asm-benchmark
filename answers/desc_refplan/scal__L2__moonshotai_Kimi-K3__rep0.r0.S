    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}; xmm0 low lane = a
    movq    %rdi, %rax             # rax = n
    andq    $-4, %rax              # rax = n & -4 (end of vector part)
    xorl    %ecx, %ecx             # i = 0

.Lvec:                             # vector part: 4 doubles per iteration
    cmpq    %rax, %rcx
    jge     .Ltail
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec

.Ltail:                            # scalar part: remaining n & 3 elements
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
