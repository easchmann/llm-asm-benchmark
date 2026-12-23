    .section .rodata
    .align 8
c0_2:
    .double 0.2

    .text

    .macro STENCIL SRC, DST
    movq $1, %r9
1:
    cmpq %rbp, %r9
    jg 2f
    movq %r9, %r10
    imulq %r14, %r10
    movq $1, %r8
3:
    cmpq %rbp, %r8
    jg 4f
    movq %r10, %rax
    addq %r8, %rax
    movsd (\SRC, %rax, 8), %xmm0
    movsd -8(\SRC, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(\SRC, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    leaq (%rax, %r14), %r11
    movsd (\SRC, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    movq %rax, %r11
    subq %r14, %r11
    movsd (\SRC, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (\DST, %rax, 8)
    incq %r8
    jmp 3b
4:
    incq %r9
    jmp 1b
2:
    .endm

    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r15        /* tsteps */
    movq %rsi, %r14        /* n */
    movq %rdx, %r12        /* A */
    movq %rcx, %r13        /* B */

    leaq -2(%r14), %rbp    /* rbp = n - 2 (inclusive upper bound) */

    movsd c0_2(%rip), %xmm8

    testq %r15, %r15
    jz .Ldone

.Ltloop:
    STENCIL %r12, %r13     /* B = f(A) */
    STENCIL %r13, %r12     /* A = f(B) */
    decq %r15
    jnz .Ltloop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size jacobi2d, .-jacobi2d
