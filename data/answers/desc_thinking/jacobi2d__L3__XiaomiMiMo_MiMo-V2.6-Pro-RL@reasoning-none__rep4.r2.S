    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r14
    movq %rdi, %r15
    movq %rdx, %r12
    movq %rcx, %r13

    movq %r14, %rbx
    shlq $3, %rbx

    testq %r15, %r15
    jle .Ldone
    cmpq $3, %r14
    jl .Ldone

    vbroadcastsd .zero_pt_two(%rip), %ymm7

.Ltstep:
    movq %r12, %rsi
    movq %r13, %rdi

    movq %r14, %rax
    subq $2, %rax

    leaq (%rsi), %r8
    leaq (%rsi, %rbx), %r9
    leaq (%rsi, %rbx, 2), %r10
    leaq (%rdi, %rbx), %r11

.Lrow1:
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    movq %r14, %rcx
    subq $2, %rcx

    cmpq $4, %rcx
    jb .Lscl1

.Lvec1:
    vmovupd (%r9), %ymm0
    vaddpd (%r8), %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vmovupd -8(%r9), %ymm1
    vaddpd 8(%r9), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11

    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lvec1

.Lscl1:
    testq %rcx, %rcx
    jz .Lnextrow1

.Lsclloop1:
    movsd (%r9), %xmm0
    addsd (%r8), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %rcx
    jnz .Lsclloop1

.Lnextrow1:
    movq %r14, %rcx
    decq %rcx
    shlq $3, %rcx
    addq %rbx, %r8
    subq %rcx, %r8
    addq %rbx, %r9
    subq %rcx, %r9
    addq %rbx, %r10
    subq %rcx, %r10
    addq %rbx, %r11
    subq %rcx, %r11
    decq %rax
    jnz .Lrow1

    movq %r13, %rsi
    movq %r12, %rdi

    movq %r14, %rax
    subq $2, %rax

    leaq (%rsi), %r8
    leaq (%rsi, %rbx), %r9
    leaq (%rsi, %rbx, 2), %r10
    leaq (%rdi, %rbx), %r11

.Lrow2:
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    movq %r14, %rcx
    subq $2, %rcx

    cmpq $4, %rcx
    jb .Lscl2

.Lvec2:
    vmovupd (%r9), %ymm0
    vaddpd (%r8), %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vmovupd -8(%r9), %ymm1
    vaddpd 8(%r9), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11

    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lvec2

.Lscl2:
    testq %rcx, %rcx
    jz .Lnextrow2

.Lsclloop2:
    movsd (%r9), %xmm0
    addsd (%r8), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %rcx
    jnz .Lsclloop2

.Lnextrow2:
    movq %r14, %rcx
    decq %rcx
    shlq $3, %rcx
    addq %rbx, %r8
    subq %rcx, %r8
    addq %rbx, %r9
    subq %rcx, %r9
    addq %rbx, %r10
    subq %rcx, %r10
    addq %rbx, %r11
    subq %rcx, %r11
    decq %rax
    jnz .Lrow2

    decq %r15
    jnz .Ltstep

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .align 8
.zero_pt_two:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
