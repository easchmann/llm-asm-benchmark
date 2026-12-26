.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Arguments on stack (original rsp = rbp + 8):
    # rbp+8  = tmp
    # rbp+16 = A
    # rbp+24 = B
    # rbp+32 = C
    # rbp+40 = D
    movq 8(%rbp), %r14
    movq 16(%rbp), %r15
    movq 24(%rbp), %r12
    movq 32(%rbp), %r13
    movq 40(%rbp), %rbx

    movsd %r8, %xmm7
    movsd %r9, %xmm6

    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)

    # Part 1
    xorl %ecx, %ecx
.L1_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L1_i_end

    movq -24(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r15, %rax, 8), %rax

    movq -16(%rbp), %r11
    imulq %rcx, %r11
    leaq (%r14, %r11, 8), %r11

    xorl %edx, %edx
.L1_j:
    movq -16(%rbp), %rax
    cmpq %rdx, %rax
    jge .L1_j_end

    leaq (%r11, %rdx, 8), %r10

    xorpd %xmm0, %xmm0
    xorl %esi, %esi
.L1_k:
    movq -24(%rbp), %rax
    cmpq %rsi, %rax
    jge .L1_k_end

    movsd (%rax_A, %rsi, 8), %xmm1
    movq -16(%rbp), %rax
    imulq %rsi, %rax
    leaq (%r12, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movsd (%rax), %xmm2

    mulsd %xmm1, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0

    addl $1, %esi
    jmp .L1_k
.L1_k_end:
    movsd %xmm0, (%r10)

    addl $1, %edx
    jmp .L1_j
.L1_j_end:
    addq $1, %rcx
    jmp .L1_i
.L1_i_end:

    # Part 2
    xorl %ecx, %ecx
.L2_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L2_i_end

    xorl %edx, %edx
.L2_j:
    movq -32(%rbp), %rax
    cmpq %rdx, %rax
    jge .L2_j_end

    movq -32(%rbp), %rax
    imulq %rcx, %rax
    leaq (%rbx, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax

    movsd (%rax), %xmm0
    mulsd %xmm6, %xmm0

    movq -16(%rbp), %r11
    imulq %rcx, %r11
    leaq (%r14, %r11, 8), %r11

    leaq (%r13, %rdx, 8), %r10

    xorl %esi, %esi
.L2_k:
    movq -16(%rbp), %rax
    cmpq %rsi, %rax
    jge .L2_k_end

    movsd (%r11, %rsi, 8), %xmm1
    movq -32(%rbp), %rax
    imulq %rsi, %rax
    leaq (%r10, %rax, 8), %rax
    movsd (%rax), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addl $1, %esi
    jmp .L2_k
.L2_k_end:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
