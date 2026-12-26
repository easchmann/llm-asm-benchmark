# FINAL CLEAN VERSION
.globl mvt
.text
mvt:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbp  # rbp = n
    movq %rsi, %r12  # r12 = x1
    movq %rdx, %r13  # r13 = x2
    movq %rcx, %r14  # r14 = y_1
    movq %r8,  %r15  # r15 = y_2
    movq %r9,  %rbx  # rbx = A
    
    xorq %r10, %r10  # r10 = i

.Louter_loop:
    cmpq %rbp, %r10
    jge .Ldone
    
    movq %r10, %rax
    imulq %rbp, %rax
    leaq (%rbx, %rax, 8), %r8  # r8 = &A[i*n]
    
    # x1[i] as scalar start for sum1
    vmovsd (%r12, %r10, 8), %xmm0  # sum1 = x1[i]
    vmovsd (%r13, %r10, 8), %xmm1  # sum2 = x2[i]
    
    # Column index register: starts at i, increments by n each k
    movq %r10, %rdi  # rdi = i (column offset index for A[k*n + i])
    
    xorq %rsi, %rsi  # k = 0

.Linner_loop:
    movq %rbp, %rcx
    subq %rsi, %rcx
    cmpq $4, %rcx
    jl .Ltail
    
    # Vectorize sum1: process 4 elements at a time
    vmovupd (%r14, %rsi, 8), %ymm2   # y_1[k:k+3]
    vmovupd (%r8, %rsi, 8), %ymm4    # A[i*n + k:k+3]
    vmulpd %ymm4, %ymm2, %ymm2       # products
    # Horizontal sum of 4 doubles in ymm2 added to xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2       # xmm2 = [p0+p2, p1+p3]
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2       # xmm2 = p0+p1+p2+p3
    vaddsd %xmm2, %xmm0, %xmm0       # sum1 += ...
    
    # Scalar sum2 for 4 elements
    vmovsd (%rbx, %rdi, 8), %xmm5            # A[k*n + i]
    vmulsd (%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    addq %rbp, %rdi
    
    vmovsd (%rbx, %rdi, 8), %xmm5
    vmulsd 8(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    addq %rbp, %rdi
    
    vmovsd (%rbx, %rdi, 8), %xmm5
    vmulsd 16(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    addq %rbp, %rdi
    
    vmovsd (%rbx, %rdi, 8), %xmm5
    vmulsd 24(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    addq %rbp, %rdi
    
    addq $4, %rsi
    jmp .Linner_loop

.Ltail:
    testq %rcx, %rcx
    jz .Lstore

.Ltail_loop:
    vmovsd (%r8, %rsi, 8), %xmm2
    vmulsd (%r14, %rsi, 8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    vmovsd (%rbx, %rdi, 8), %xmm3
    vmulsd (%r15, %rsi, 8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    addq %rbp, %rdi
    
    incq %rsi
    cmpq %rbp, %rsi
    jl .Ltail_loop

.Lstore:
    vmovsd %xmm0, (%r12, %r10, 8)
    vmovsd %xmm1, (%r13, %r10, 8)
    
    incq %r10
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
