.text
.globl scal
.type scal, @function
scal:
    # Broadcast a to four double-precision lanes; xmm0 retains a.
    vbroadcastsd %xmm0, %ymm1

    xorl %eax, %eax              # i = 0
    movq %rdi, %rcx
    andq $-4, %rcx               # V = n rounded down to a multiple of 4

.Lvector_loop:
    cmpq %rcx, %rax
    jge .Lscalar_loop

    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)

    addq $4, %rax
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rax
    jge .Ldone

    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax,8)

    incq %rax
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal

.section .note.GNU-stack,"",@progbits
