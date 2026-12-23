    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}
    xorl %eax, %eax                 # i = 0

    # Main loop: process 16 doubles per iteration.
    movq %rdi, %rcx
    andq $-16, %rcx                 # Largest multiple of 16 <= n
    testq %rcx, %rcx
    je .Lsetup_vec4

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd  32(%rsi,%rax,8), %ymm3
    vmovupd  64(%rsi,%rax,8), %ymm4
    vmovupd  96(%rsi,%rax,8), %ymm5

    vmulpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm1, %ymm5, %ymm5

    vmovupd %ymm2,   (%rsi,%rax,8)
    vmovupd %ymm3,  32(%rsi,%rax,8)
    vmovupd %ymm4,  64(%rsi,%rax,8)
    vmovupd %ymm5,  96(%rsi,%rax,8)

    addq $16, %rax
    cmpq %rcx, %rax
    jb .Lloop16

.Lsetup_vec4:
    # Process remaining complete groups of four doubles.
    movq %rdi, %rcx
    andq $-4, %rcx
    cmpq %rcx, %rax
    jae .Ltail

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)

    addq $4, %rax
    cmpq %rcx, %rax
    jb .Lloop4

.Ltail:
    # Process the final zero to three elements.
    cmpq %rdi, %rax
    jae .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jb .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
