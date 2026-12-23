    .globl syrk
    .text
    .type syrk, @function
syrk:
    # n in rdi, m in rsi, C in rdx, A in rcx
    # alpha in xmm0, beta in xmm1

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %rbx          # rbx = m
    andq $-4, %rbx           # rbx = m & -4

    movq %rdi, %r14          # r14 = n
    movq %rsi, %r15          # r15 = m
    movq %rdx, %r12          # r12 = C base
    movq %rcx, %r13          # r13 = A base

    xorl %edx, %edx          # i = 0
    movq %r12, %r9           # r9 = C row i pointer
    movq %r13, %r8           # r8 = A row i pointer

.loop_i:
    cmpq %rdx, %r14
    jge .done

    xorl %r11d, %r11d        # j = 0
    movq %r13, %r10          # r10 = A row j pointer

.loop_j:
    cmpq %r11, %rdx
    jg .end_j

    # Compute dot product of A[i][k] and A[j][k] for k = 0..m-1
    # A[i] at r8, A[j] at r10

    # Vector part: process 4 at a time up to rbx elements
    vpxor %ymm2, %ymm2, %ymm2

    movq %rbx, %rcx          # limit for vector part
    xorl %eax, %eax          # k = 0

.vloop:
    cmpq %rcx, %rax
    jge .vdone
    vmovupd 8*(%rax, %r8, 1), %ymm3
    vmovupd 8*(%rax, %r10, 1), %ymm4
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    addq $4, %rax
    jmp .vloop

.vdone:
    # Reduce ymm2 to a scalar in xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vshufpd $0x1, %xmm2, %xmm2, %xmm4
    vaddpd %xmm2, %xmm4, %xmm2
    vmovsd %xmm2, %xmm3

    # Scalar tail: k = rbx to m-1
    movq %rbx, %rax          # rax = start of scalar tail
    cmpq %r15, %rax
    jge .scalardone

.scalartail:
    vmovsd 8*(%rax, %r8, 1), %xmm4
    vmovsd 8*(%rax, %r10, 1), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    addq $1, %rax
    cmpq %r15, %rax
    jl .scalartail

.scalardone:
    # xmm3 = dot product d

    # C[i][j] = beta * C[i][j] + alpha * d
    leaq 8*(%r11, %r9, 1), %rax
    vmovsd (%rax), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmulsd %xmm0, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)

    # Advance r10 by 8*m (next row j)
    leaq 8*(%r15, 1), %rax
    addq %rax, %r10
    addq $1, %r11
    jmp .loop_j

.end_j:
    # Advance r9 by 8*n (next row i of C)
    leaq 8*(%r14, 1), %rax
    addq %rax, %r9
    # Advance r8 by 8*m (next row i of A)
    leaq 8*(%r15, 1), %rax
    addq %rax, %r8
    addq $1, %rdx
    jmp .loop_i

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
