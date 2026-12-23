.text
.globl scal
.type scal, @function
scal:
    # RCX = n rounded down to a multiple of four.
    movq        %rdi, %rcx
    andq        $-4, %rcx

    # RAX is the element index; YMM1 contains four copies of a.
    xorl        %eax, %eax
    vbroadcastsd %xmm0, %ymm1

    testq       %rcx, %rcx
    je          .Ltail

.Lvector_loop:
    vmovupd     (%rsi,%rax,8), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%rsi,%rax,8)

    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lvector_loop

.Ltail:
    cmpq        %rdi, %rax
    jae         .Ldone

    vmovsd      (%rsi,%rax,8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi,%rax,8)

    incq        %rax
    jmp         .Ltail

.Ldone:
    vzeroupper
    ret
.size scal, .-scal

.section .note.GNU-stack,"",@progbits
