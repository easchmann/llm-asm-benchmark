    .text
    .globl atax
    .type atax, @function

atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13     # r13 = m
    movq %rsi, %r14     # r14 = n
    movq %rdx, %r12     # r12 = A
    movq %rcx, %r15     # r15 = x
    movq %r8, %rbx      # rbx = y
    # r9 = tmp

    # Zero y[0..n-1]
    xorq %rax, %rax     # rax = j
1:
    cmpq %r14, %rax
    jae 2f
    movq $0, (%rbx, %rax, 8)
    incq %rax
    jmp 1b
2:

    # Main loop: for i = 0 to m-1
    xorq %rax, %rax     # rax = i
3:
    cmpq %r13, %rax
    jae 4f

    # Compute row pointer: row i of A starts at A + i*n*8
    movq %rax, %rcx
    imulq %r14, %rcx    # rcx = i * n
    shlq $3, %rcx       # rcx = i * n * 8
    leaq (%r12, %rcx), %rcx  # rcx = &A[i*n]

    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorq %rdx, %rdx     # rdx = j
    xorps %xmm0, %xmm0  # accumulator
5:
    cmpq %r14, %rdx
    jae 6f
    movsd (%rcx, %rdx, 8), %xmm1
    movsd (%r15, %rdx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp 5b
6:
    movsd %xmm0, (%r9, %rax, 8)  # tmp[i] = accumulator

    # y[j] += A[i*n+j] * tmp[i] for all j
    movsd (%r9, %rax, 8), %xmm1  # xmm1 = tmp[i]
    xorq %rdx, %rdx
7:
    cmpq %r14, %rdx
    jae 8f
    movsd (%rcx, %rdx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rbx, %rdx, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%rbx, %rdx, 8)
    incq %rdx
    jmp 7b
8:

    incq %rax
    jmp 3b
4:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
