    .text
    .globl scal
    .type scal, @function
scal:
    # Broadcast a to four double-precision lanes, preserving XMM0.
    vbroadcastsd %xmm0, %ymm1

    xorl %eax, %eax              # i = 0
    movq %rdi, %rcx
    andq $-4, %rcx               # v = n rounded down to a multiple of 4

    cmpq %rcx, %rax
    jge .Lremainder_test

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq $4, %rax
    cmpq %rcx, %rax
    jl .Lvector_loop

.Lremainder_test:
    cmpq %rdi, %rax
    jge .Ldone

.Lscalar_loop:
    vmulsd (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd %xmm2, (%rsi,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
