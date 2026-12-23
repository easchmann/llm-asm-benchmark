    .text
    .globl heat3d
    .type heat3d, @function

.macro BODY_PD
    vmovupd (%r14,%rax), %ymm0
    vaddpd %ymm0, %ymm0, %ymm1
    vmovupd (%r10,%rax), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%r11,%rax), %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd (%r12,%rax), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%r13,%rax), %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd 8(%r14,%rax), %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%r14,%rax), %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax)
.endm

.macro BODY_SD
    vmovsd (%r14,%rax), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%r10,%rax), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r11,%rax), %xmm2, %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd (%r12,%rax), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%r13,%rax), %xmm3, %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd 8(%r14,%rax), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%r14,%rax), %xmm4, %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rax)
.endm

# STEP src, dst  (register names without %)
.macro STEP src, dst
    lea (%\src,%r9), %r14
    add %r8, %r14
    add $8, %r14
    lea (%\dst,%r9), %r15
    add %r8, %r15
    add $8, %r15
    lea -2(%rsi), %rax
    mov %rax, -16(%rsp)          # i counter
1:  # i loop
    lea -2(%rsi), %rax
    mov %rax, -8(%rsp)           # j counter
2:  # j loop
    lea (%r14,%r9), %r10
    mov %r14, %r11
    sub %r9, %r11
    lea (%r14,%r8), %r12
    mov %r14, %r13
    sub %r8, %r13
    xor %eax, %eax
3:  # vector loop
    cmp %rbp, %rax
    jg 4f
    BODY_PD
    add $32, %rax
    jmp 3b
4:  # scalar tail
    cmp %rbx, %rax
    jge 5f
    BODY_SD
    add $8, %rax
    jmp 4b
5:
    add %r8, %r14
    add %r8, %r15
    decq -8(%rsp)
    jnz 2b
    lea (%r8,%r8), %rax
    add %rax, %r14
    add %rax, %r15
    decq -16(%rsp)
    jnz 1b
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # red-zone slots below rsp are used (no calls made)
    lea (,%rsi,8), %r8
    mov %rsi, %r9
    imul %r8, %r9
    lea -16(%r8), %rbx
    lea -32(%rbx), %rbp
    mov $0x3fc0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    test %rdi, %rdi
    jle 9f
8:
    STEP rdx, rcx
    STEP rcx, rdx
    dec %rdi
    jnz 8b
9:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
