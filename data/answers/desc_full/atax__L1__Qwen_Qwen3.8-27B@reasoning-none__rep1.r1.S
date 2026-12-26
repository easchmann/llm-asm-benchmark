    .text
    .globl atax
    .type atax, @function

atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12     # r12 = m
    movq %rsi, %r13     # r13 = n
    movq %rdx, %r14     # r14 = A
    movq %rcx, %r15     # r15 = x
    movq %r8, %rbx      # rbx = y
    movq %r9, %rbp      # rbp = tmp

    # Zero y[0..n-1]
    # y has n elements, each 8 bytes
    # We need to zero n doubles. Let's use a loop.
    movq $0, %rax
    xorl %ecx, %ecx     # ecx = 0
1:
    cmpq %r13, %rax
    jae 2f
    movq $0, (%rbx, %rax, 8)
    incq %rax
    jmp 1b
2:

    # Main loop: for i = 0 to m-1
    xorq %rax, %rax     # rax = i
3:
    cmpq %r12, %rax
    jae 4f

    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # A row i starts at A + i*n (element index)
    # Let's compute base pointer for row i: A + i*n*8
    movq %rax, %rcx
    imulq %r13, %rcx    # rcx = i * n
    shlq $3, %rcx       # rcx = i * n * 8 (byte offset)
    leaq (%r14, %rcx), %r12   # r12 = &A[i*n] (row pointer)

    xorl %edx, %edx     # edx = j
    xorps %xmm0, %xmm0  # accumulator for dot product
5:
    cmpq %r13, %rdx
    jae 6f
    # Load A[i*n + j] and x[j], multiply, add to accumulator
    # A[i*n+j] is at r12 + j*8
    # x[j] is at r15 + j*8
    movsd (%r12, %rdx, 8), %xmm1
    movsd (%r15, %rdx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rdx
    jmp 5b
6:
    # Store tmp[i]
    # tmp[i] is at rbp + i*8
    movsd %xmm0, (%rbp, %rax, 8)
    
    # Now y[j] += A[i*n+j] * tmp[i] for all j
    # tmp[i] is in xmm0, but we need it for multiplication.
    # Let's reload or keep it. Let's use xmm1 for tmp[i]
    movsd (%rbp, %rax, 8), %xmm1  # xmm1 = tmp[i]
    xorl %edx, %edx            # edx = j
7:
    cmpq %r13, %rdx
    jae 8f
    # Load A[i*n+j] from r12 + j*8
    # Load y[j] from rbx + j*8
    # y[j] += A[i*n+j] * tmp[i]
    movsd (%r12, %rdx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2   # xmm2 = A[i*n+j] * tmp[i]
    vaddsd (%rbx, %rdx, 8), %xmm2, %xmm2  # xmm2 = y[j] + xmm2
    vmovsd %xmm2, (%rbx, %rdx, 8)  # y[j] = xmm2
    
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
    popq %rbp
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
