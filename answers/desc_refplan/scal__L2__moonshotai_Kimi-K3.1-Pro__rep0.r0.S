    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %ecx, %ecx             # rcx = i
    vbroadcastsd %xmm0, %ymm0       # ymm0 = { a, a, a, a }

    cmpq    %rax, %rcx
    jge     .Lscalar_entry

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_entry:
    cmpq    %rdi, %rcx
    jge     .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
