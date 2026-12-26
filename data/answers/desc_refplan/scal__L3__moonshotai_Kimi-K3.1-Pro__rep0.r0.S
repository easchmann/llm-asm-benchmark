    .text
    .globl scal
    .type scal, @function
scal:
    movq        %rdi, %rax
    andq        $-4, %rax
    xorl        %ecx, %ecx
    vbroadcastsd %xmm0, %ymm0

    cmpq        %rax, %rcx
    jge         .Lscalar_loop

.Lvector_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     %ymm1, (%rsi,%rcx,8)
    addq        $4, %rcx
    cmpq        %rax, %rcx
    jl          .Lvector_loop

.Lscalar_loop:
    cmpq        %rdi, %rcx
    jge         .Ldone
    vmulsd      (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd      %xmm1, (%rsi,%rcx,8)
    incq        %rcx
    jmp         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
