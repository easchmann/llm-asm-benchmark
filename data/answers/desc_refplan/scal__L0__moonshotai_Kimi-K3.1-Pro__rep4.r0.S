    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd    %xmm0, %ymm0

    movq            %rdi, %rax
    andq            $-4, %rax
    xorl            %ecx, %ecx

.Lvector_test:
    cmpq            %rax, %rcx
    jge             .Lscalar_test

    vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rcx,8)

    addq            $4, %rcx
    jmp             .Lvector_test

.Lscalar_test:
    cmpq            %rdi, %rcx
    jge             .Ldone

.Lscalar_loop:
    vmovsd          (%rsi,%rcx,8), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi,%rcx,8)

    incq            %rcx
    cmpq            %rdi, %rcx
    jl              .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
