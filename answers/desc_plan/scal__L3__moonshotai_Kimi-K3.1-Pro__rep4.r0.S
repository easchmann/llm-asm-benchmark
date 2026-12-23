    .text
    .globl scal
    .type scal, @function
scal:
    # rcx = nv = n & ~3, the number of elements handled by vectors
    movq    %rdi, %rcx
    andq    $-4, %rcx

    # rax = i = 0; ymm1 = {a, a, a, a}
    xorl    %eax, %eax
    vbroadcastsd %xmm0, %ymm1

    cmpq    %rcx, %rax
    jge     .Lremainder

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lremainder:
    cmpq    %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

    incq    %rax
    jmp     .Lremainder

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
