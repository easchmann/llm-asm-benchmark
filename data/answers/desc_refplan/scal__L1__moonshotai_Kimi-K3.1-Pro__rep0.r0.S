    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq        %rdi, %rax
    andq        $-4, %rax          # rax = n rounded down to a multiple of 4
    xorl        %ecx, %ecx         # i = 0
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}

.Lvector_loop:
    cmpq        %rax, %rcx
    jae         .Lscalar_test

    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     %ymm1, (%rsi,%rcx,8)

    addq        $4, %rcx
    jmp         .Lvector_loop

.Lscalar_test:
    cmpq        %rdi, %rcx
    jae         .Ldone

.Lscalar_loop:
    vmulsd      (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd      %xmm1, (%rsi,%rcx,8)

    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
