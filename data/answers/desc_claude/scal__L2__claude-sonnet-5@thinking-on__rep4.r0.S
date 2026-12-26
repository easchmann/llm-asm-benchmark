.globl scal
.type scal,@function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}
    xorq    %rax, %rax             # rax = index
    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = largest multiple of 4 <= n

.Lvec_loop:
    cmpq    %rcx, %rax
    jge     .Lrem_loop
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Lrem_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret
