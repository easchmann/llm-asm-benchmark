    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .size jacobi2d, .-jacobi2d

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12        # r12 = n
    movq %rdx, %r13        # r13 = A
    movq %rcx, %r14        # r14 = B
    movq %rdi, %r15        # r15 = tsteps

    movsd .Lconst_0.2(%rip), %xmm0

.Louter:
    # Pass 1: A -> B
    movq %r12, %rax
    salq $3, %rax
    leaq (%r13, %rax), %r10
    leaq (%r14, %rax), %r11

    movq %r12, %rbx
    subq $2, %rbx

.Li1:
    movq %r12, %rax
    salq $3, %rax

    movq %r10, %r8
    subq %rax, %r8
    addq $8, %r8

    movq %r10, %r9

    leaq 8(%r10), %rdi
    leaq 16(%r10), %rcx

    movq %r10, %rsi
    addq %rax, %rsi
    addq $8, %rsi

    leaq 8(%r11), %rax

    movq %r12, %rdx
    subq $2, %rdx
.Lj1:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    movsd (%rdi), %xmm3
    movsd (%rcx), %xmm4
    movsd (%rsi), %xmm5

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    addq $8, %r8
    addq $8, %r9
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rax

    decq %rdx
    jnz .Lj1

    movq %r12, %rax
    salq $3, %rax
    addq %rax, %r10
    addq %rax, %r11

    decq %rbx
    jnz .Li1

    # Pass 2: B -> A
    movq %r12, %rax
    salq $3, %rax
    leaq (%r14, %rax), %r10
    leaq (%r13, %rax), %r11

    movq %r12, %rbx
    subq $2, %rbx

.Li2:
    movq %r12, %rax
    salq $3, %rax

    movq %r10, %r8
    subq %rax, %r8
    addq $8, %r8

    movq %r10, %r9

    leaq 8(%r10), %rdi
    leaq 16(%r10), %rcx

    movq %r10, %rsi
    addq %rax, %rsi
    addq $8, %rsi

    leaq 8(%r11), %rax

    movq %r12, %rdx
    subq $2, %rdx
.Lj2:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    movsd (%rdi), %xmm3
    movsd (%rcx), %xmm4
    movsd (%rsi), %xmm5

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    addq $8, %r8
    addq $8, %r9
    addq $8, %rdi
    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rax

    decq %rdx
    jnz .Lj2

    movq %r12, %rax
    salq $3, %rax
    addq %rax, %r10
    addq %rax, %r11

    decq %rbx
    jnz .Li2

    decq %r15
    jnz .Louter

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lconst_0.2:
    .double 0.2
