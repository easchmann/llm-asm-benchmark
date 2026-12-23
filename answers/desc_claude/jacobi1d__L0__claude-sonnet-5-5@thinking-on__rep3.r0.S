    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov $1, %r8d
    lea -1(%rsi), %r9
.Lvec\@:
    lea 4(%r8), %rax
    cmp %r9, %rax
    jg .Ltail\@
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd (\src,%r8,8), %ymm0, %ymm0
    vaddpd 8(\src,%r8,8), %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    add $4, %r8
    jmp .Lvec\@
.Ltail\@:
    cmp %r9, %r8
    jge .Ldone\@
    vmovsd -8(\src,%r8,8), %xmm0
    vaddsd (\src,%r8,8), %xmm0, %xmm0
    vaddsd 8(\src,%r8,8), %xmm0, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (\dst,%r8,8)
    inc %r8
    jmp .Ltail\@
.Ldone\@:
.endm

jacobi1d:
    mov $0x4008000000000000, %rax
    vmovq %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
.Louter:
    test %rdi, %rdi
    jle .Lend
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec %rdi
    jmp .Louter
.Lend:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
