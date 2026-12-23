    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    lea (\src,%r8), %r9          # src row 1
    lea (\dst,%r8), %r10         # dst row 1
    mov $1, %r11                 # i
1:  # row loop
    lea (%r9,%r8), %r12          # row below
    mov %r9, %r13
    sub %r8, %r13                # row above
    mov $1, %rax                 # j
2:  # vector loop
    lea 3(%rax), %r14
    cmp %rbx, %r14
    jae 3f
    vmovupd (%r9,%rax,8), %ymm0
    vaddpd -8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd 8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd (%r12,%rax,8), %ymm0, %ymm0
    vaddpd (%r13,%rax,8), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add $4, %rax
    jmp 2b
3:  # scalar loop
    cmp %rbx, %rax
    jae 4f
    vmovsd (%r9,%rax,8), %xmm0
    vaddsd -8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd (%r12,%rax,8), %xmm0, %xmm0
    vaddsd (%r13,%rax,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp 3b
4:
    add %r8, %r9
    add %r8, %r10
    inc %r11
    cmp %rbx, %r11
    jb 1b
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov $0x3FC999999999999A, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    lea -1(%rsi), %rbx           # n-1
    lea (,%rsi,8), %r8           # row stride in bytes
5:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    dec %rdi
    jnz 5b
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
