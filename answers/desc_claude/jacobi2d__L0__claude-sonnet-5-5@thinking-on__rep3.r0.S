.text
.globl jacobi2d
.type jacobi2d, @function

.macro SWEEP src, dst
    lea (\src,%r11), %r8
    lea (\dst,%r11), %r9
    mov $1, %rbx
1:  # row loop
    mov %r8, %r12
    sub %r11, %r12
    lea (%r8,%r11), %r13
    mov $1, %r10
2:  # vector loop
    lea 3(%r10), %rax
    cmp %rsi, %rax
    jge 3f
    vmovupd (%r8,%r10,8), %ymm0
    vaddpd -8(%r8,%r10,8), %ymm0, %ymm0
    vaddpd 8(%r8,%r10,8), %ymm0, %ymm0
    vaddpd (%r13,%r10,8), %ymm0, %ymm0
    vaddpd (%r12,%r10,8), %ymm0, %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    add $4, %r10
    jmp 2b
3:  # scalar tail
    cmp %rsi, %r10
    jge 4f
    vmovsd (%r8,%r10,8), %xmm0
    vaddsd -8(%r8,%r10,8), %xmm0, %xmm0
    vaddsd 8(%r8,%r10,8), %xmm0, %xmm0
    vaddsd (%r13,%r10,8), %xmm0, %xmm0
    vaddsd (%r12,%r10,8), %xmm0, %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10,8)
    inc %r10
    jmp 3b
4:
    add %r11, %r8
    add %r11, %r9
    inc %rbx
    cmp %rsi, %rbx
    jl 1b
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    mov %rsi, %r11
    shl $3, %r11
    lea -1(%rsi), %rsi
    movabs $0x3FC999999999999A, %rax
    vmovq %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1
5:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    dec %rdi
    jnz 5b
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
