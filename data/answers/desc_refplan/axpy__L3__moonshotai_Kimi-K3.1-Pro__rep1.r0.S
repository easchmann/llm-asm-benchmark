.text
.globl axpy
.type axpy, @function
axpy:
    # rax = n rounded down to a multiple of four
    movq        %rdi, %rax
    andq        $-4, %rax

    # Broadcast a to all four double-precision lanes.
    vbroadcastsd %xmm0, %ymm0
    xorl        %ecx, %ecx          # i = 0

    testq       %rax, %rax
    je          .Ltail_test

.Lvector_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     (%rdx,%rcx,8), %ymm2
    vaddpd      %ymm2, %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rcx,8)

    addq        $4, %rcx
    cmpq        %rax, %rcx
    jb          .Lvector_loop

.Ltail_test:
    cmpq        %rdi, %rcx
    jae         .Ldone

.Lscalar_loop:
    vmulsd      (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rcx,8)

    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits
