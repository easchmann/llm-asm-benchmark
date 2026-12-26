    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rdi=tsteps rsi=n rdx=A rcx=B
    leaq -2(%rsi), %rbp          # m = n-2
    leaq (,%rsi,8), %r9          # R = n*8
    movq %r9, %r8
    imulq %rsi, %r8              # S = n*n*8
    movq %r8, %r10
    negq %r10                    # -S
    movq %r9, %r11
    negq %r11                    # -R
    movabsq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    movabsq $0x4018000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

    .macro PASS src, dst
    leaq 8(%r8,%r9), %r15        # row offset
    movq %rbp, %r12
.Li\@:
    movq %rbp, %r13
.Lj\@:
    movq %r15, %rbx
    movq %rbp, %r14
.Lk4\@:
    cmpq $4, %r14
    jb .Lk1\@
    leaq (\src,%rbx), %rax
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vaddpd 8(%rax), %ymm1, %ymm1
    vaddpd (%rax,%r8), %ymm1, %ymm1
    vaddpd (%rax,%r10), %ymm1, %ymm1
    vaddpd (%rax,%r9), %ymm1, %ymm1
    vaddpd (%rax,%r11), %ymm1, %ymm1
    vmulpd %ymm14, %ymm0, %ymm2
    vsubpd %ymm2, %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rbx)
    addq $32, %rbx
    subq $4, %r14
    jmp .Lk4\@
.Lk1\@:
    testq %r14, %r14
    jz .Lkd\@
    leaq (\src,%rbx), %rax
    vmovsd (%rax), %xmm0
    vmovsd -8(%rax), %xmm1
    vaddsd 8(%rax), %xmm1, %xmm1
    vaddsd (%rax,%r8), %xmm1, %xmm1
    vaddsd (%rax,%r10), %xmm1, %xmm1
    vaddsd (%rax,%r9), %xmm1, %xmm1
    vaddsd (%rax,%r11), %xmm1, %xmm1
    vmulsd %xmm14, %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (\dst,%rbx)
    addq $8, %rbx
    decq %r14
    jmp .Lk1\@
.Lkd\@:
    addq %r9, %r15
    decq %r13
    jnz .Lj\@
    addq %r9, %r15
    addq %r9, %r15
    decq %r12
    jnz .Li\@
    .endm

.Lstep:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    decq %rdi
    jnz .Lstep

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
