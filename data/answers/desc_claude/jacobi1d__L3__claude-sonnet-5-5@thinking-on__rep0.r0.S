    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .macro PASS src, dst
    mov $1, %rax
    lea -1(%rsi), %r8
1:
    lea 4(%rax), %r9
    cmp %r8, %r9
    jg 2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd (\src,%rax,8), %ymm0, %ymm0
    vaddpd 8(\src,%rax,8), %ymm0, %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    add $4, %rax
    jmp 1b
2:
    cmp %r8, %rax
    jge 3f
    vmovsd -8(\src,%rax,8), %xmm0
    vaddsd (\src,%rax,8), %xmm0, %xmm0
    vaddsd 8(\src,%rax,8), %xmm0, %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (\dst,%rax,8)
    inc %rax
    jmp 2b
3:
    .endm

jacobi1d:
    vbroadcastsd .Lthird(%rip), %ymm1
    test %rdi, %rdi
    jle .Ldone
.Louter:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec %rdi
    jnz .Louter
.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .quad 0x3FD5555555555555

    .section .note.GNU-stack,"",@progbits
