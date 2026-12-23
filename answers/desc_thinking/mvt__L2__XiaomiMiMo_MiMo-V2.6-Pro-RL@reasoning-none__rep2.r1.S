.globl mvt
.text
mvt:
    # Arguments:
    # rdi: n
    # rsi: x1
    # rdx: x2
    # rcx: y_1
    # r8:  y_2
    # r9:  A

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments to callee-saved registers
    movq %rdi, %rbp  # rbp = n
    movq %rsi, %r12  # r12 = x1
    movq %rdx, %r13  # r13 = x2
    movq %rcx, %r14  # r14 = y_1
    movq %r8,  %r15  # r15 = y_2
    movq %r9,  %rbx  # rbx = A
    
    # Initialize i = 0
    xorq %r10, %r10  # r10 = i

.Louter_loop:
    cmpq %rbp, %r10
    jge .Ldone
    
    # Offset for current row i: offset = i * n * 8
    movq %r10, %rax
    imulq %rbp, %rax
    shlq $3, %rax            # rax = i * n * 8
    
    # Load x1[i] and x2[i]
    vmovsd (%r12, %r10, 8), %xmm0  # xmm0 = x1[i]
    vmovsd (%r13, %r10, 8), %xmm1  # xmm1 = x2[i]
    
    # Pointer to row i of A
    leaq (%rbx, %rax), %rdi   # rdi = &A[i*n]
    
    # Inner loop over k
    xorq %rsi, %rsi            # rsi = k = 0

.Linner_loop:
    # remaining = n - k
    movq %rbp, %rcx
    subq %rsi, %rcx
    cmpq $4, %rcx
    jl .Ltail
    
    # Load y_1[k:k+3] and y_2[k:k+3]
    vmovupd (%r14, %rsi, 8), %ymm2   # ymm2 = y_1[k:k+3]
    vmovupd (%r15, %rsi, 8), %ymm3   # ymm3 = y_2[k:k+3]
    
    # Load A[i*n + k:k+3] (contiguous)
    vmovupd (%rdi, %rsi, 8), %ymm4   # ymm4 = A[i*n + k:k+3]
    
    # sum1 += A[i*n + k:k+3] * y_1[k:k+3]
    vmulpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # For sum2: need A[k:n + i] for k, k+1, k+2, k+3
    # These are strided by n*8 bytes
    # We'll use scalar operations for sum2 since gather is expensive
    
    # A[k*n + i] * y_2[k]
    movq %rsi, %rcx
    imulq %rbp, %rcx
    addq %r10, %rcx
    vmovsd (%rbx, %rcx, 8), %xmm5
    vmulsd 0(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    # A[(k+1)*n + i] * y_2[k+1]
    addq %rbp, %rcx
    vmovsd (%rbx, %rcx, 8), %xmm5
    vmulsd 8(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    # A[(k+2)*n + i] * y_2[k+2]
    addq %rbp, %rcx
    vmovsd (%rbx, %rcx, 8), %xmm5
    vmulsd 16(%r15, %rsi, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    
    # A[(k+3)*n + i] * y_2[k+3]
    addq %rbp, %rcx
    vmovsd (%rbx, %rcx, 8), %xmm6
    vmulsd 24(%r15, %rsi, 8), %xmm6, %xmm6
    vaddsd %xmm6, %xmm1, %xmm1
    
    addq $4, %rsi
    jmp .Linner_loop

.Ltail:
    testq %rcx, %rcx
    jz .Lreduce

.Ltail_loop:
    # A[i*n + k] * y_1[k]
    vmovsd (%rdi, %rsi, 8), %xmm2
    vmulsd (%r14, %rsi, 8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    # A[k*n + i] * y_2[k]
    movq %rsi, %rcx
    imulq %rbp, %rcx
    addq %r10, %rcx
    vmovsd (%rbx, %rcx, 8), %xmm3
    vmulsd (%r15, %rsi, 8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    
    incq %rsi
    cmpq %rbp, %rsi
    jl .Ltail_loop

.Lreduce:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    
    # Store results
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
