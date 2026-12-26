.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r14         # tsteps
    movq %rsi, %r12         # n
    movq %rdx, %r13         # A
    movq %rcx, %r15         # B

    # Calculate vector loop count: (n-2)/4
    leaq -2(%r12), %rax
    xorq %rdx, %rdx
    movq $4, %rdi
    divq %rdi
    movq %rax, %r11         # vector_count

    # Check if any vector work
    testq %r11, %r11
    jz 2f

    # Broadcast 1/3
    vmovss .LC0(%rip), %xmm0
    vbroadcastss %xmm0, %ymm0

    # Pre-calculate offsets
    leaq -8(%r13), %r8      # A - 1
    leaq 8(%r13), %r9       # A + 1
    leaq -8(%r15), %r10     # B - 1
    leaq 8(%r15), %rax      # B + 1

    # Main time step loop
1:
    xorq %rbp, %rbp         # vector index i

    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
2:
    vmovupd (%r8,%rbp,8), %ymm1
    vaddpd (%r13,%rbp,8), %ymm1, %ymm1
    vaddpd (%r9,%rbp,8), %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%rbp,8)
    addq $4, %rbp
    cmpq %r11, %rbp
    jne 2b

    # Swap A and B pointers and offsets
    movq %r13, %rdx
    movq %r15, %r13
    movq %rdx, %r15

    movq %r8, %rdx
    movq %r10, %r8
    movq %rdx, %r10

    movq %r9, %rdx
    movq %rax, %r9
    movq %rdx, %rax

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    xorq %rbp, %rbp
3:
    vmovupd (%r8,%rbp,8), %ymm1
    vaddpd (%r13,%rbp,8), %ymm1, %ymm1
    vaddpd (%r9,%rbp,8), %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%rbp,8)
    addq $4, %rbp
    cmpq %r11, %rbp
    jne 3b

    # Swap back
    movq %r13, %rdx
    movq %r15, %r13
    movq %rdx, %r15

    movq %r8, %rdx
    movq %r10, %r8
    movq %rdx, %r10

    movq %r9, %rdx
    movq %rax, %r9
    movq %rdx, %rax

    decq %r14
    jnz 1b

    # Scalar tail loop for remaining elements
2:
    movq $1, %rbp           # i = 1
    leaq -2(%r12), %r11     # end = n-2
    cmpq %r11, %rbp
    jg 9f

    movq %r13, %r8          # cur_A
    movq %r15, %r9          # cur_B

10:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    vmovsd -8(%r8,%rbp,8), %xmm1
    vaddsd (%r8,%rbp,8), %xmm1, %xmm1
    vaddsd 8(%r8,%rbp,8), %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rbp,8)

    addq $1, %rbp
    cmpq %r11, %rbp
    jle 10b

    # Swap pointers
    movq %r8, %r10
    movq %r9, %r8
    movq %r10, %r9

    movq $1, %rbp
11:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    vmovsd -8(%r8,%rbp,8), %xmm1
    vaddsd (%r8,%rbp,8), %xmm1, %xmm1
    vaddsd 8(%r8,%rbp,8), %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rbp,8)

    addq $1, %rbp
    cmpq %r11, %rbp
    jle 11b

    # Swap back
    movq %r8, %r10
    movq %r9, %r8
    movq %r10, %r9

    decq %r14
    jnz 2b

9:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 4
.LC0:
    .long 0x3eaaaaab      # 1.0/3.0 as float

.section .text
.size jacobi1d, . - jacobi1d
