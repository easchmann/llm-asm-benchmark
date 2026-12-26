# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save original n for later use
    movq %rdi, %r8
    
    # Handle n < 4 with scalar loop
    cmpq $4, %rdi
    jl .Lscalar_loop
    
    # Use AVX for 4-element chunks
    vbroadcastsd %xmm0, %ymm8
    
    # Process main 4-element chunks
    movq %rdi, %rax          # n
    andq $-4, %rax           # n4 = n & ~3
    xorl %ecx, %ecx          # i = 0
    
.Lloop4:
    cmpq %rcx, %rax
    je .Ldone4
    
    vmovupd (%rsi,%rcx,8), %ymm0   # load x[i:i+3]
    vmovupd (%rdx,%rcx,8), %ymm1   # load y[i:i+3]
    vfmadd231pd %ymm8, %ymm0, %ymm1 # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back
    
    addq $4, %rcx
    jmp .Lloop4

.Ldone4:
    # Handle remainder (0-3 elements)
    movq %r8, %rax
    andq $3, %rax           # rem = n % 4
    jz .Ldone
    
    # Handle 2-element chunk if needed
    cmpq $2, %rax
    jl .Lone
    
    vmovupd (%rsi,%rcx,8), %xmm1   # load x[i:i+1]
    vmovupd (%rdx,%rcx,8), %xmm2   # load y[i:i+1]
    vfmadd231pd %xmm0, %xmm1, %xmm2 # xmm2 = a*x + y
    vmovupd %xmm2, (%rdx,%rcx,8)   # store back
    
    addq $2, %rcx
    subq $2, %rax

.Lone:
    # Handle 1 element if needed
    cmpq $0, %rax
    je .Ldone
    movsd (%rsi,%rcx,8), %xmm3    # load x[i]
    movsd (%rdx,%rcx,8), %xmm4    # load y[i]
    mulsd %xmm0, %xmm3            # a*x
    addsd %xmm4, %xmm3            # a*x + y
    movsd %xmm3, (%rdx,%rcx,8)    # store
    
    ret

.Ldone:
    ret

# Scalar loop for small n (1-3 elements)
.Lscalar_loop:
    xorl %ecx, %ecx
.Lscalar_loop_inner:
    cmpq %rcx, %rdi
    je .Ldone
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lscalar_loop_inner

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
