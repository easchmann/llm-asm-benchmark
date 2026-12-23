    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a into all 4 lanes

    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4
    xorq    %rcx, %rcx

    cmpq    %rax, %rcx
    jge     .Lrem

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lloop4

.Lrem:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop1

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
