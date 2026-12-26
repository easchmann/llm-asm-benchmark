    .macro JACOBI_SWEEP
    movq $1, %r8
    leaq (%rdi,%r15), %r9
    leaq (%rsi,%r15), %r10
    cmpq %rbp, %r8
    jg .Lsweep_done\@

.Lrow_loop\@:
    movq $1, %r11
    cmpq %r14, %r11
    jg .Lscalar_entry\@

.Lvector_loop\@:
    leaq (%r9,%r11,8), %rcx

    vmovupd (%rcx), %ymm0
    vmovupd -8(%rcx), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd 8(%rcx), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    leaq (%rcx,%r15), %rax
    vmovupd (%rax), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    movq %rcx, %rax
    subq %r15, %rax
    vmovupd (%rax), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)

    addq $4, %r11
    cmpq %r14, %r11
    jle .Lvector_loop\@

.Lscalar_entry\@:
    cmpq %rbp, %r11
    jg .Lrow_done\@

.Lscalar_loop\@:
    leaq (%r9,%r11,8), %rcx

    vmovsd (%rcx), %xmm0
    vmovsd -8(%rcx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd 8(%rcx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    leaq (%rcx,%r15), %rax
    vmovsd (%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %rcx, %rax
    subq %r15, %rax
    vmovsd (%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r11,8)

    incq %r11
    cmpq %rbp, %r11
    jle .Lscalar_loop\@

.Lrow_done\@:
    incq %r8
    addq %r15, %r9
    addq %r15, %r10
    cmpq %rbp, %r8
    jle .Lrow_loop\@

.Lsweep_done\@:
    .endm

    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx
    movq %rdx, %r12
    movq %rcx, %r13
    leaq -2(%rsi), %rbp
    leaq -5(%rsi), %r14
    leaq (,%rsi,8), %r15

    vbroadcastsd .LC0(%rip), %ymm7

.Ltime_loop:
    movq %r12, %rdi
    movq %r13, %rsi
    JACOBI_SWEEP

    movq %r13, %rdi
    movq %r12, %rsi
    JACOBI_SWEEP

    decq %rbx
    jnz .Ltime_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata,"a",@progbits
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
