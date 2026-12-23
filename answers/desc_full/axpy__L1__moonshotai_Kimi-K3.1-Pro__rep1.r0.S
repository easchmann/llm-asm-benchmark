.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1       # ymm1 = { a, a, a, a }

    xorl %eax, %eax                 # i = 0
    movq %rdi, %rcx                 # remaining elements

    cmpq $4, %rcx
    jb .Ltail_setup

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq $4, %rax
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lvector_loop

.Ltail_setup:
    testq %rcx, %rcx
    je .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%rax,8)

    incq %rax
    decq %rcx
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits
