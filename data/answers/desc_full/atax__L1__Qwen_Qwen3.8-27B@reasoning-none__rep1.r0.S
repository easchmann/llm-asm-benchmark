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
    movq $0, %rax
    xorl %ecx, %ecx     # ecx = 0
1:
    cmpq %r13, %rax
    jae 2f
    movq $0, 8*%rax(%rbx)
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
    movq %rax, %rcx
    imulq %r13, %rcx    # rcx = i * n
    xorl %edx, %edx     # edx = j
    xorps %xmm0, %xmm0  # accumulator for dot product
5:
    cmpq %r13, %rdx
    jae 6f
    # Load A[i*n + j] and x[j], multiply, add to accumulator
    leaq 8*%rcx(%r14), %rsi     # rsi = &A[i*n]
    # Actually, let's compute the address for A[i*n+j]:
    # addr = A + 8*(i*n + j)
    movq %rcx, %r8
    addq %rdx, %r8          # r8 = i*n + j
    salq $3, %r8            # r8 = 8*(i*n+j)
    addq %r14, %r8          # r8 = &A[i*n+j]
    
    salq $3, %rdx
    movsd (%r8), %xmm1
    vmulsd 8*%rdx(%r15), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    addq $8, %rdx           # Undo salq, increment j
    incq %rdx
    jmp 5b
6:
    # Store tmp[i]
    # tmp[i] = xmm0 (lane 0)
    movsd %xmm0, 8*%rax(%rbp)
    
    # Now y[j] += A[i*n+j] * tmp[i] for all j
    movsd 8*%rax(%rbp), %xmm1  # xmm1 = tmp[i]
    xorl %edx, %edx            # edx = j
7:
    cmpq %r13, %rdx
    jae 8f
    # Load A[i*n+j]
    movq %rcx, %r8
    addq %rdx, %r8
    salq $3, %r8
    addq %r14, %r8
    
    # Load y[j], add A[i*n+j] * tmp[i], store back
    salq $3, %rdx
    vmovsd (%r8), %xmm2
    vmulpd %xmm1, %xmm2
    vaddsd 8*%rdx(%rbx), %xmm2, %xmm2
    vmovsd %xmm2, 8*%rdx(%rbx)
    
    addq $8, %rdx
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
