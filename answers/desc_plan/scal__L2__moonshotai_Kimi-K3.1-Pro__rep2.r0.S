.text
.globl scal
.type scal, @function

scal:
    # RCX = n rounded down to a multiple of four.
    movq        %rdi, %rcx
    andq        $-4, %rcx

    # RAX = element index; YMM1 = [a, a, a, a].
    xorl        %eax, %eax
    vbroadcastsd %xmm0, %ymm1

.Lvector_test:
    cmpq        %rcx, %rax
    jae         .Ltail_test

    vmovupd     (%rsi,%rax,8), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%rsi,%rax,8)

    addq        $4, %rax
    jmp         .Lvector_test

.Ltail_test:
    cmpq        %rdi, %rax
    jae         .Ldone

.Ltail_loop:
    vmovsd      (%rsi,%rax,8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi,%rax,8)

    incq        %rax
    cmpq        %rdi, %rax
    jb          .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
