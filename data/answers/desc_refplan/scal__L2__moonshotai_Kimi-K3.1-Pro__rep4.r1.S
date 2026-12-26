.text
.globl scal
.type scal, @function
scal:
    # System V: n in rdi, a in xmm0, x in rsi.
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rax
    andq $-4, %rax              # End of four-element vector portion.
    xorl %ecx, %ecx             # i = 0

.Lvector_loop:
    cmpq %rax, %rcx
    jae .Lscalar_loop
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jae .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal

.section .note.GNU-stack,"",@progbits
